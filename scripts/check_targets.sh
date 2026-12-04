#!/bin/bash
# Pre-delete guard. Read-only: it deletes nothing, it only says whether each
# path may be deleted. Run it on every path right before an rm / move-to-Trash.
#
# Usage: bash check_targets.sh [--hours N] [--allow-recent] <absolute path>...
#
# One line per path:
#   OK      nothing found against deleting it
#   RECENT  a file inside changed within the last N hours (default 6): treat it as in use
#   BLOCK   protected user data, too broad, a mount point, another volume,
#           or a running process is using it
#   GONE    the path does not exist (nothing to do)
#
# Exit code: 0 = every path OK/GONE, 1 = at least one BLOCK, 2 = RECENT but no BLOCK.
#
# --allow-recent turns RECENT into OK. Use it only for a regenerable cache whose
# owner you have identified (e.g. a package cache a build just wrote to) - never
# to get past a folder you cannot explain.
#
# The check is deliberately one-sided: OK means "no objection found", not
# "proven safe". Classification (cache vs user data) is still the reader's job.

set -u
if [ "$(uname -s)" != "Darwin" ]; then
  echo "This script is macOS only (found: $(uname -s)). Nothing was done."
  exit 1
fi
HOURS=6
ALLOW_RECENT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --hours) HOURS="${2:-6}"; shift 2 ;;
    --allow-recent) ALLOW_RECENT=1; shift ;;
    --) shift; break ;;
    -*) echo "unknown option: $1"; exit 64 ;;
    *) break ;;
  esac
done
if [ $# -eq 0 ]; then
  echo "usage: bash check_targets.sh [--hours N] [--allow-recent] <absolute path>..."
  exit 64
fi

H="$(cd "$HOME" 2>/dev/null && pwd -P)"
[ -n "$H" ] || { echo "cannot resolve HOME"; exit 64; }

# under A B : A is B or inside B
under() { case "$1" in "$2"|"$2"/*) return 0 ;; esac; return 1; }

# physical absolute path, without following a final symlink
canon() {
  local p="$1" d b
  [ "$p" = "/" ] && { echo "/"; return 0; }
  p="${p%/}"
  d="$(cd "$(dirname "$p")" 2>/dev/null && pwd -P)" || return 1
  b="$(basename "$p")"
  if [ "$d" = "/" ]; then echo "/$b"; else echo "$d/$b"; fi
}

human() { awk -v s="${1:-0}" 'BEGIN { u="K"; if (s>=1048576) { s/=1048576; u="G" } else if (s>=1024) { s/=1024; u="M" } printf "%.1f%s", s, u }'; }

# path|why it is protected. A target that is one of these, sits inside one,
# or contains one is refused.
PROTECTED="$H/Library/Mobile Documents|iCloud Drive files (deleting here deletes them from iCloud)
$H/Library/CloudStorage|cloud drive files
$H/Library/Caches/CloudKit|iCloud sync state
$H/Library/Group Containers/group.com.apple.VoiceMemos.shared|Voice Memos recordings
$H/Library/Application Support/Google/Chrome|Chrome profile (bookmarks, logins, extensions)
$H/Library/Application Support/Microsoft Edge|Edge profile
$H/Library/Application Support/BraveSoftware|Brave profile
$H/Library/Application Support/Arc|Arc profile
$H/Library/Application Support/Firefox|Firefox profile
$H/Library/Safari|Safari data
$H/Library/Mail|Mail store
$H/Library/Messages|Messages history
$H/Library/Keychains|keychains
$H/Library/Containers/com.kakao.KakaoTalkMac|messenger chats and media (clean inside the app)
$H/Library/Containers/com.docker.docker|Docker data (use: docker system prune)
$H/Library/Developer/CoreSimulator/Devices|simulator devices and their app data (use: xcrun simctl delete <UDID>, after asking)
$H/Library/Developer/Xcode/Archives|release archives and dSYMs
$H/.claude/projects|agent session history (past conversations cannot be resumed without it)
$H/.ssh|SSH keys
$H/.gnupg|GPG keys
$H/Documents|user documents
$H/Desktop|user files
$H/Pictures|photos
$H/Movies|user videos
$H/Music|user music
/System|system files (simulator runtimes: use xcrun simctl runtime delete <UUID>)
/usr|system files
/bin|system files
/sbin|system files
/Applications|app bundles (uninstall the app instead)
/Library/Apple|system files
/private/var/db|system databases
/private/var/vm|swap and sleep image"

# exact paths that are never deleted whole: pick the folders inside instead
TOO_BROAD="/
/Users
/Library
/private
/private/var
/private/var/folders
/private/tmp
/opt
$H
$H/Library
$H/Library/Application Support
$H/Library/Caches
$H/Library/Containers
$H/Library/Group Containers
$H/Library/Developer
$H/Downloads
$H/.claude"

PSALL="$(ps -axo pid,etime,command 2>/dev/null)"
LSOF="$(lsof -n -P -Fpcn 2>/dev/null)"
MOUNTS="$(mount 2>/dev/null | sed -n 's/^.* on \(\/.*\) (.*$/\1/p')"
HOME_DEV="$(stat -f %d "$H" 2>/dev/null)"
# session ids of agent processes that are running right now
LIVE_IDS="$(echo "$PSALL" | grep -v "Helpers/disclaimer" |
  grep -oE -- '--(resume|session-id)[= ][0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' |
  sed -E 's/^--(resume|session-id)[= ]//' | sort -u)"
[ -n "$PSALL" ] || echo "!! WARNING: ps printed nothing - process checks are blind, treat every OK below as unverified"

n_ok=0; n_recent=0; n_block=0

for raw in "$@"; do
  case "$raw" in
    /*) ;;
    *) echo "BLOCK   -  $raw"; echo "        - not an absolute path"; n_block=$((n_block+1)); continue ;;
  esac
  case "$raw/" in
    */../*|*/./*) echo "BLOCK   -  $raw"; echo "        - contains . or .. : give the plain absolute path"; n_block=$((n_block+1)); continue ;;
  esac
  t="$(canon "$raw")" || { echo "GONE    -  $raw"; continue; }
  if [ ! -e "$t" ] && [ ! -L "$t" ]; then echo "GONE    -  $t"; continue; fi

  block=""; recent=""
  add() { block="${block}        - $1
"; }

  # 1. too broad
  while IFS= read -r b; do
    [ "$t" = "$b" ] && add "too broad: delete specific folders inside it, not the whole thing"
  done <<EOF
$TOO_BROAD
EOF

  # 2. protected data
  while IFS='|' read -r pp why; do
    [ -n "$pp" ] || continue
    if under "$t" "$pp"; then add "protected: $why"
    elif under "$pp" "$t" && [ -e "$pp" ]; then add "contains protected data: $pp ($why)"
    fi
  done <<EOF
$PROTECTED
EOF

  # 3. mount points / other volumes
  dev="$(stat -f %d "$t" 2>/dev/null)"
  if [ -n "$dev" ] && [ -n "$HOME_DEV" ] && [ "$dev" != "$HOME_DEV" ]; then
    add "on a different volume or inside a mounted disk image: not space on the main disk, and not this script's call"
  fi
  while IFS= read -r mp; do
    [ -n "$mp" ] && [ "$mp" != "/" ] || continue
    if [ "$mp" != "$t" ] && under "$mp" "$t"; then add "contains a mount point: $mp (du counts it, the disk does not)"; fi
  done <<EOF
$MOUNTS
EOF

  # 4. running processes
  for id in $LIVE_IDS; do
    pid="$(echo "$PSALL" | grep -F -- "$id" | grep -v "Helpers/disclaimer" | awk 'NR==1 { print $1 }')"
    case "$t/" in
      */"$id"/*) add "agent session $id is running (pid $pid): this is its work folder" ;;
      *) if [ -d "$t" ] && [ -n "$(find "$t" -maxdepth 4 -type d -name "$id" 2>/dev/null | head -1)" ]; then
           add "contains the work folder of running agent session $id (pid $pid)"
         fi ;;
    esac
  done
  cmdhit="$(echo "$PSALL" | grep -v -e "check_targets.sh" -e "to_trash.sh" |
    awk -v t="$t" '{ i=index($0,t); if (i) { c=substr($0,i+length(t),1); if (c==""||c=="/"||c==" "||c=="\"") { print $1 " up " $2 ": " substr($0, index($0,$3), 70); exit } } }')"
  [ -n "$cmdhit" ] && add "named on the command line of pid $cmdhit"
  openhit="$(echo "$LSOF" | awk -v t="$t" '
    /^p/ { pid=substr($0,2) } /^c/ { cmd=substr($0,2) }
    /^n/ { n=substr($0,2); if (n==t || index(n,t "/")==1) { print pid " (" cmd ") has open: " n; exit } }')"
  [ -n "$openhit" ] && add "in use by pid $openhit"

  # already refused: skip the slow walks (recent-file search, size)
  if [ -n "$block" ]; then
    echo "BLOCK   -  $t"; printf "%s" "$block"; n_block=$((n_block+1)); continue
  fi

  # 5. recent changes inside
  if [ -d "$t" ] && [ ! -L "$t" ]; then
    rf="$(find "$t" -type f ! -name .DS_Store -mmin "-$((HOURS*60))" -print 2>/dev/null | head -1)"
  elif [ -f "$t" ]; then
    rf="$(find "$t" -mmin "-$((HOURS*60))" -print 2>/dev/null | head -1)"
  else rf=""; fi
  [ -n "$rf" ] && recent="        - changed in the last ${HOURS}h: $rf ($(stat -f '%Sm' -t '%Y-%m-%d %H:%M' "$rf" 2>/dev/null))
"

  size="$(human "$(du -sk "$t" 2>/dev/null | cut -f1)")"
  if [ -n "$recent" ] && [ "$ALLOW_RECENT" -eq 0 ]; then
    echo "RECENT  $size  $t"; printf "%s" "$recent"; n_recent=$((n_recent+1))
  else
    echo "OK      $size  $t"
    [ -n "$recent" ] && printf "%s        (allowed by --allow-recent)\n" "$recent"
    n_ok=$((n_ok+1))
  fi
done

echo
echo "check done: $n_ok OK, $n_recent RECENT, $n_block BLOCK - act only on the OK lines. Sizes are du sizes (APFS clones are over-counted). Nothing was deleted."
[ "$n_block" -gt 0 ] && exit 1
[ "$n_recent" -gt 0 ] && exit 2
exit 0
