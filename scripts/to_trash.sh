#!/bin/bash
# Move paths to the Trash instead of deleting them, so a wrong call can be undone.
#
# Usage: bash to_trash.sh [--allow-recent] <absolute path>...
#
# Runs check_targets.sh on every path first and moves nothing unless all of
# them pass. Each run gets its own folder, ~/.Trash/storage-cleanup-<time>/,
# with a WHERE-FROM.txt that lists where every item came from.
#
# Disk space is NOT freed until the Trash is emptied; that step is the user's.

set -u
if [ "$(uname -s)" != "Darwin" ]; then
  echo "This script is macOS only (found: $(uname -s)). Nothing was done."
  exit 1
fi
DIR="$(cd "$(dirname "$0")" && pwd)"
ALLOW=""
if [ "${1:-}" = "--allow-recent" ]; then ALLOW="--allow-recent"; shift; fi
if [ $# -eq 0 ]; then
  echo "usage: bash to_trash.sh [--allow-recent] <absolute path>..."
  exit 64
fi

bash "$DIR/check_targets.sh" $ALLOW "$@"
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "to_trash: nothing was moved (the check above did not pass, exit $rc)"
  exit "$rc"
fi

TRASH="$HOME/.Trash"
[ -d "$TRASH" ] || { echo "to_trash: no Trash folder at $TRASH - nothing was moved"; exit 1; }
BATCH="$TRASH/storage-cleanup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BATCH" || { echo "to_trash: cannot create $BATCH - nothing was moved"; exit 1; }
TRASH_DEV="$(stat -f %d "$TRASH")"

fail=0
for p in "$@"; do
  p="${p%/}"
  [ -e "$p" ] || [ -L "$p" ] || continue
  if [ "$(stat -f %d "$p")" != "$TRASH_DEV" ]; then
    echo "SKIPPED (on another volume, moving would copy it): $p"; fail=1; continue
  fi
  name="$(basename "$p")"; dest="$BATCH/$name"; i=2
  while [ -e "$dest" ]; do dest="$BATCH/$name-$i"; i=$((i+1)); done
  if mv "$p" "$dest"; then
    printf '%s\t%s\n' "$(basename "$dest")" "$p" >> "$BATCH/WHERE-FROM.txt"
    echo "moved:  $p"
    echo "    ->  $dest"
  else
    echo "FAILED: $p"; fail=1
  fi
done

echo
echo "Space is not freed until the Trash is emptied (leave that to the user)."
echo "To undo: mv \"<path in Trash>\" \"<original path>\" - originals are listed in $BATCH/WHERE-FROM.txt"
exit "$fail"
