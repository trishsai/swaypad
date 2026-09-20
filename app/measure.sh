#!/bin/zsh
# ./measure.sh <pid | Swaypad.app> [max MB]
# Prints the physical footprint, the "Memory" number in Activity Monitor, in one line.
# Given an app: starts it idle in the menu bar (tutorial skipped for this launch only, no
# preference written), waits SETTLE seconds (30), measures, quits it. Exits 1 above max MB.
# Idle on macOS 15.6, Apple silicon: about 9 MB.
target=$1; max=$2
[[ -n $target ]] || { echo "usage: $0 <pid | Swaypad.app> [max MB]" >&2; exit 2; }
if [[ -d $target ]]; then
  "$target/Contents/MacOS/Swaypad" -didFinishTutorial YES &
  pid=$!
  trap 'kill $pid 2>/dev/null' EXIT
  sleep ${SETTLE:-30}
else
  pid=$target
fi
mb=$(/usr/bin/footprint -f bytes $pid 2>/dev/null | awk '/phys_footprint:/{printf "%.1f", $2/1048576}')
[[ -n $mb ]] || { echo "Could not measure process $pid. Is it still running?" >&2; exit 2; }
echo "Swaypad footprint: $mb MB"
if [[ -n $max ]] && (( mb > max )); then echo "Over the $max MB limit." >&2; exit 1; fi
