#!/bin/bash
# Read-only survey of where disk space goes on macOS.
# Deletes nothing of the user's (it only removes its own temp files on exit).
#
# Usage: bash survey.sh [ROWS] [SECTIONS]
#   ROWS      lines per folder listing (default 12)
#   SECTIONS  comma-separated section names (default: all)
#
#   fast sections (seconds):        volume mounts sim agents procs sessions apps
#   slow sections (tens of seconds): temp system home logs
#
# Examples:
#   bash survey.sh                           # everything, about 1-2 min
#   bash survey.sh 12 volume,mounts,sim      # simulator question, a few seconds
#   bash survey.sh 12 volume,procs,sessions  # "can I delete this temp folder?" question
#
# Fast sections print first, so a partly finished output file is already useful.
# Sizes come from `du`, which over-counts APFS clones. The "volume" and "mounts"
# sections are there so the reader can tell real usage from phantom usage.
#
# Lines starting with "!! WARNING" mean a command did not answer the way this
# script expects (new OS version, missing permission). Read them first: a
# section that printed nothing is NOT evidence that there is nothing there.

set -u
if [ "$(uname -s)" != "Darwin" ]; then
  echo "This script is macOS only (found: $(uname -s)). Nothing was done."
  exit 1
fi
ROWS="${1:-12}"
SECTIONS="${2:-all}"
TESTED_MACOS="27.0"     # versions this script and references/locations.md were checked against
TESTED_XCODE="27.2"
shopt -s nullglob dotglob   # include hidden entries; unmatched globs vanish

WARNINGS=0
warn() { echo "!! WARNING: $*"; WARNINGS=$((WARNINGS+1)); }

want() { [ "$SECTIONS" = "all" ] || case ",$SECTIONS," in *",$1,"*) return 0;; *) return 1;; esac; }

human() {
  awk -F'\t' '{ s=$1; u="K";
    if (s>=1048576) { s=s/1048576; u="G" } else if (s>=1024) { s=s/1024; u="M" }
    printf "%8.1f%s  %s\n", s, u, $2 }'
}

section() { echo; echo; echo "=============== $1 ==============="; }

# One du pass per big tree, reused by every listing under it. Walking the home
# folder once instead of once per listing is what keeps the full survey short.
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/survey.XXXXXX")" || { echo "cannot create temp dir"; exit 1; }
trap 'rm -f "$TMPD"/*.du; rmdir "$TMPD" 2>/dev/null' EXIT
SCAN=""
# scan <root> <depth>
scan() {
  SCAN="$TMPD/$(echo "$1" | tr '/ ' '__').du"
  [ -f "$SCAN" ] && return 0
  du -x -k -d "$2" "$1" 2>/dev/null > "$SCAN"
  [ -s "$SCAN" ] || warn "du printed nothing for $1 (no permission, or the folder is missing)"
}
# kids <dir> : biggest direct children of <dir>, read from the last scan
kids() {
  local d="$1"
  [ -d "$d" ] || return 0
  echo
  echo "## $d"
  { awk -F'\t' -v p="$d/" 'index($2,p)==1 { r=substr($2,length(p)+1); if (r!="" && index(r,"/")==0) print }' "$SCAN"
    find "$d" -maxdepth 1 -type f -size +20M -exec du -k {} + 2>/dev/null
  } | sort -n | tail -"$ROWS" | human
}
# top <dir> : same listing with a direct du (for small trees outside any scan)
top() {
  local d="$1"
  [ -d "$d" ] || return 0
  echo
  echo "## $d"
  du -sk "$d"/* 2>/dev/null | sort -n | tail -"$ROWS" | human
}

OSV="$(sw_vers -productVersion 2>/dev/null)"
echo "survey.sh checked against macOS $TESTED_MACOS.x / Xcode $TESTED_XCODE - this Mac: macOS ${OSV:-unknown}"
case "$OSV" in
  "${TESTED_MACOS%%.*}".*) ;;
  *) warn "macOS major version differs from the checked one. Folder locations and command output may have changed: trust what the commands print here over references/locations.md, and inspect anything unfamiliar by hand" ;;
esac

# ------------------------------------------------------------ volume
if want volume; then
section "VOLUME TRUTH (real usage; compare du totals against this)"
DF="$(df -k /System/Volumes/Data 2>/dev/null | tail -1 |
  awk '$3 ~ /^[0-9]+$/ { printf "Data volume: used %.1f GB, free %.1f GB\n", $3*1024/1e9, $4*1024/1e9 }')"
if [ -n "$DF" ]; then echo "$DF"; else
  warn "could not read /System/Volumes/Data with df; raw output follows. Find the real free space before quoting any number"
  df -k / /System/Volumes/Data 2>&1
fi
echo
APFS="$(diskutil apfs list 2>/dev/null |
  grep -E "Capacity In Use By Volumes|Capacity Not Allocated|Name:|Capacity Consumed" |
  sed 's/^[| +>-]*//')"
if [ -n "$APFS" ]; then echo "$APFS"; else warn "diskutil apfs list gave nothing recognizable (format changed or not APFS)"; fi
echo
echo "# local Time Machine snapshots"
tmutil listlocalsnapshots / 2>&1
echo
echo "# swap / sleepimage"
ls -lh /private/var/vm 2>/dev/null | tail -n +2
fi

# ------------------------------------------------------------ mounts
if want mounts; then
section "MOUNT POINTS du DOUBLE-COUNTS (not real usage at these paths)"
mount | grep -E "cryptexd|CoreSimulator/Volumes|DeviceFS" | sed 's/^.* on \//\//' | cut -c1-160
fi

# ------------------------------------------------------------ sim
if want sim; then
section "SIMULATORS"
if command -v xcrun >/dev/null 2>&1; then
  XCV="$(xcodebuild -version 2>/dev/null | head -2)"
  echo "$XCV"
  case "$XCV" in
    *"Xcode ${TESTED_XCODE%%.*}."*) ;;
    "") warn "xcodebuild -version printed nothing (full Xcode not installed or not selected); the lists below may be empty for that reason" ;;
    *) warn "Xcode major version differs from the checked one ($TESTED_XCODE): simctl output may look different, read the raw lines below" ;;
  esac
  echo
  echo "# runtime images (real size, last used)"
  RAW="$(xcrun simctl runtime list -v 2>&1)"
  RT="$(echo "$RAW" | grep -E "^(iOS|watchOS|tvOS|visionOS|xrOS) |Size:|Last Used|State:" | cut -c1-140)"
  if [ -n "$RT" ]; then
    echo "$RT"
    echo "$RT" | grep -q "Size:" || warn "runtime list has no 'Size:' lines; sizes must be read another way (du on /System/Library/AssetsV2/com_apple_MobileAsset_iOSSimulatorRuntime)"
    echo "$RT" | grep -q "Last Used" || warn "runtime list has no 'Last Used' lines; do not call a runtime unused without another sign of use"
  elif [ -n "$RAW" ]; then
    warn "simctl runtime list output was not recognized; raw output follows"
    echo "$RAW" | head -40
  else
    echo "(no runtimes listed)"
  fi
  echo
  echo "# devices (size | runtime | name); ~17M = never booted, bigger = holds app data (ask separately before deleting)"
  NDEV=0; NNAMED=0
  DEVLINES="$(for d in "$HOME"/Library/Developer/CoreSimulator/Devices/*/; do
    p="$d/device.plist"
    [ -f "$p" ] || continue
    n=$(/usr/libexec/PlistBuddy -c "Print :name" "$p" 2>/dev/null)
    r=$(/usr/libexec/PlistBuddy -c "Print :runtime" "$p" 2>/dev/null | sed 's/com.apple.CoreSimulator.SimRuntime.//')
    s=$(du -sk "$d" 2>/dev/null | cut -f1)
    printf "%s\t%s | %s\n" "$s" "${r:-?}" "${n:-?}"
  done)"
  if [ -n "$DEVLINES" ]; then
    echo "$DEVLINES" | sort -n | tail -"$ROWS" | human
    echo "$DEVLINES" | grep -qv '? | ?$' || warn "device.plist files had no readable name/runtime (format changed); use 'xcrun simctl list devices' instead"
  else
    for d in "$HOME"/Library/Developer/CoreSimulator/Devices/*/; do NDEV=$((NDEV+1)); done
    [ "$NDEV" -gt 0 ] && warn "$NDEV device folders exist but none had a device.plist (layout changed)"
  fi
  echo
  echo "# booted now (keep their runtimes)"
  DEVS="$(xcrun simctl list devices 2>&1)"
  echo "$DEVS" | grep -q "^== Devices ==" || warn "simctl list devices output was not recognized; booted devices could not be determined - do not delete any runtime on the strength of this section"
  echo "$DEVS" | grep Booted
  echo
  echo "# unavailable devices (their runtime is gone)"
  xcrun simctl list devices unavailable 2>/dev/null | grep -v "^==" | head -10
  echo
  echo "# related caches"
  du -sh "$HOME/Library/Developer/Xcode/DerivedData" /Library/Developer/CoreSimulator/Caches/dyld/*/* \
    "$HOME"/Library/Developer/Xcode/*\ DeviceSupport/* 2>/dev/null
else
  echo "(Xcode command line tools not found)"
fi
fi

# ------------------------------------------------------------ agents
if want agents; then
section "LAUNCH AGENTS (MISSING = points at a file that no longer exists)"
DISABLED="$(launchctl print-disabled "gui/$(id -u)" 2>/dev/null)"
[ -n "$DISABLED" ] || warn "launchctl print-disabled printed nothing: this section cannot tell which agents are already disabled, check each one before suggesting to disable it"
LOADED="$(launchctl list 2>/dev/null)"
[ -n "$LOADED" ] || warn "launchctl list printed nothing: 'not loaded' below is unreliable"
for p in "$HOME"/Library/LaunchAgents/*.plist; do
  label=$(/usr/libexec/PlistBuddy -c "Print :Label" "$p" 2>/dev/null)
  [ -n "$label" ] || label="$(basename "$p") (unreadable plist)"
  flag="ok"
  prog=$(/usr/libexec/PlistBuddy -c "Print :Program" "$p" 2>/dev/null)
  [ -n "$prog" ] && [ ! -e "$prog" ] && flag="MISSING($prog)"
  for i in 0 1 2 3; do
    a=$(/usr/libexec/PlistBuddy -c "Print :ProgramArguments:$i" "$p" 2>/dev/null) || break
    case "$a" in /*) [ -e "$a" ] || flag="MISSING($a)";; esac
  done
  status=$(echo "$LOADED" | awk -v l="$label" '$3==l { print "pid=" $1 " lastexit=" $2 }')
  state=""
  echo "$DISABLED" | grep -q "\"$label\" => disabled" && state=" [already disabled]"
  err=$(/usr/libexec/PlistBuddy -c "Print :StandardErrorPath" "$p" 2>/dev/null)
  errsize=""
  [ -n "$err" ] && [ -f "$err" ] && errsize=" errlog=$(du -sh "$err" | cut -f1 | tr -d ' ')"
  echo "$flag | $label | ${status:-not loaded}$state$errsize"
done
echo
echo "# loaded non-Apple jobs whose last exit was non-zero (possible crash loops)"
echo "$LOADED" | awk 'NR>1 && $2!=0 && $3 !~ /^com\.apple\./ { print $2 "\t" $3 }' | head -20
fi

# ------------------------------------------------------------ procs
PSALL="$(ps -axo pid,ppid,etime,command 2>/dev/null)"
if want procs; then
section "LONG-RUNNING PROCESSES (>1 day) tied to temp dirs or headless browsers"
[ -n "$PSALL" ] || warn "ps printed nothing: running processes could not be checked, so nothing here proves a folder is unused"
echo "$PSALL" |
  awk '$3 ~ /-/ && ($0 ~ /--headless/ || $0 ~ /\/private\/tmp\// || $0 ~ /\/var\/folders\//) && $0 !~ /Helper/' |
  cut -c1-200 | head -15
fi

# ------------------------------------------------------------ sessions
if want sessions; then
section "AGENT SESSION FOLDERS under /private/tmp/claude-* (who is using them)"
echo "# size | folder | newest file inside | process"
echo "#   RUNNING = an agent process was started for this session id -> in use, do not delete"
echo "#   HELD    = another process names this folder on its command line -> find out what it is first"
echo "#   none    = no process names it; it is stale only if the newest file is also old"
echo "# (a folder's own date does not change when files inside it change, so look at the newest file)"
[ -n "$PSALL" ] || warn "ps printed nothing: the process column below is unreliable"
for s in /private/tmp/claude-*/*/*/; do
  id="$(basename "$s")"
  who="none"
  hit="$(echo "$PSALL" | grep -F -- "$id" | grep -v "Helpers/disclaimer" | head -1)"
  if [ -n "$hit" ]; then
    pid="$(echo "$hit" | awk '{print $1}')"
    up="$(echo "$hit" | awk '{print $3}')"
    case "$hit" in
      *"--resume=$id"*|*"--resume $id"*|*"--session-id=$id"*|*"--session-id $id"*) who="RUNNING agent pid=$pid up=$up" ;;
      *) who="HELD by pid=$pid up=$up: $(echo "$hit" | awk '{ $1=$2=$3=""; print }' | cut -c4-70)" ;;
    esac
  fi
  sz=$(du -sk "$s" 2>/dev/null | cut -f1)
  [ "$who" != "none" ] || [ "${sz:-0}" -ge 10240 ] || continue
  nf=$(find "$s" -type f -exec stat -f '%m %Sm' -t '%Y-%m-%d %H:%M' {} + 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2-)
  printf "%s\t%s | newest file: %s | %s\n" "${sz:-0}" "${s#/private/tmp/}" "${nf:-none}" "$who"
done | sort -n | human
echo "(folders under 10MB with no process are left out)"
fi

# ------------------------------------------------------------ apps
if want apps; then
section "INSTALLED APPS (to spot leftover data of removed apps)"
ls /Applications "$HOME/Applications" 2>/dev/null | tr '\n' ';'
echo
fi

# ------------------------------------------------------------ temp
if want temp; then
section "PER-USER TEMP (T = temp, C = cache, X = code-sign clones)"
UDIR="$(dirname "$(getconf DARWIN_USER_TEMP_DIR)")"
scan "$UDIR" 2
kids "$UDIR"
kids "$UDIR/T"
kids "$UDIR/C"
kids "$UDIR/X"
for d in "$UDIR"/X/*code_sign_clone*; do
  echo
  echo "# $(basename "$d"): $(ls "$d" | wc -l | tr -d ' ') clones (APFS clones: du size is mostly phantom)"
done
scan /private/tmp 2
kids /private/tmp
for d in /private/tmp/claude-*; do kids "$d"; done
echo
echo "(per-session detail: section 'sessions')"
fi

# ------------------------------------------------------------ system
if want system; then
section "SYSTEM AREAS"
scan /Library 3
kids /Library
kids /Library/Developer
kids /Library/Developer/CoreSimulator
kids "/Library/Application Support"
top /System/Library/AssetsV2
top /private/var
fi

# ------------------------------------------------------------ home
if want home; then
section "HOME (one pass over the whole home folder)"
scan "$HOME" 5
kids "$HOME/Library/Developer"
kids "$HOME/Library/Developer/Xcode"
kids "$HOME/Library/Developer/Xcode/iOS DeviceSupport"
kids "$HOME/Library/Developer/CoreSimulator"
kids "$HOME/.cache"
kids "$HOME/.npm"
kids "$HOME/Library/Caches"
kids "$HOME/Library/Application Support"
kids "$HOME/Library/Containers"
kids "$HOME/Library/Group Containers"
kids "$HOME/Library"
kids "$HOME"
fi

# ------------------------------------------------------------ logs
if want logs; then
section "BIG LOG FILES (>200MB)"
find "$HOME"/.[!.]* "$HOME/Library/Logs" /Library/Logs /private/var/log \
  -maxdepth 4 -type f -name "*.log" -size +200M 2>/dev/null |
  while read -r f; do printf "%s  %s  (modified %s)\n" "$(du -sh "$f" | cut -f1)" "$f" "$(stat -f '%Sm' -t '%Y-%m-%d %H:%M' "$f")"; done
fi

echo
if [ "$WARNINGS" -gt 0 ]; then
  echo "survey done ($SECTIONS) - nothing was deleted - $WARNINGS warning(s): read the '!! WARNING' lines before trusting empty sections"
else
  echo "survey done ($SECTIONS) - nothing was deleted - no warnings"
fi
