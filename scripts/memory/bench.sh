#!/bin/bash
# Memory of Swaypad and similar apps, one at a time, on a clean Mac. Meant for a throwaway CI machine:
# it downloads and opens other people's apps, so don't run it on a Mac you care about.
#
# What is counted: "physical footprint" from Apple's footprint tool, the same figure as Memory in
# Activity Monitor, added up over every process that runs from inside the app's bundle.
# When: the app gets 45 seconds to open, then its windows are closed the ordinary way, and it is measured
# 45 seconds later. An open window can cost more than the app itself, so apps are compared without one.
# Windows that cannot be closed, such as a licence screen, stay open and are listed as "windows".
# No permission is granted, no licence is entered and nobody touches anything.
# How often: a first launch (thrown away, since many apps show a welcome window), then three more.
set -u
[ "${CI:-}" = true ] || { echo "Run this on CI, or set CI=true if you mean it."; exit 1; }
cd "$(dirname "$0")"; out=${1:-results.json}; wait=${WAIT:-45}; work=$(mktemp -d); rows=()
pids() { ps -axo pid=,command= | awk -v p="$1/" 'index($0, p) { print $1 }'; }
megabytes() { # adds up every process of the bundle
  local total=0 n=0 b
  for pid in $(pids "$1"); do
    b=$(sudo footprint -f bytes "$pid" 2>/dev/null | sed -nE 's/.*Footprint: ([0-9]+) B.*/\1/p' | head -1)
    [ -n "$b" ] && total=$((total + b)) && n=$((n + 1))
  done
  [ $n -gt 0 ] && echo "$total $n" || echo "0 0"
}
quit() { for pid in $(pids "$1"); do kill "$pid" 2>/dev/null; done; sleep 3; for pid in $(pids "$1"); do kill -9 "$pid" 2>/dev/null; done; sleep 1; }
# Closes what a person would close, and prints how many windows are left.
tidy() {
  pkill -x universalAccessAuthWarn; pkill -x UserNotificationCenter
  for pid in $(pids "$1"); do osascript - "$pid" <<'OSA' 2>&1
on run argv
  set remaining to 0
  tell application "System Events"
    repeat with p in (every process whose unix id is ((item 1 of argv) as integer))
      repeat 3 times
        repeat with w in (every window of p)
          try
            repeat with e in (entire contents of w)
              if class of e is button and (name of e is "Continue" or name of e is "Done") then click e
            end repeat
          end try
          try
            click (first button of w whose subrole is "AXCloseButton")
          end try
        end repeat
        delay 2
      end repeat
      set remaining to remaining + (count of windows of p)
    end repeat
  end tell
  return remaining
end run
OSA
  done | awk '/^[0-9]+$/ { n += $1; next } { print > "/dev/stderr" } END { print n + 0 }'
}
while IFS=$'\t' read -r name url; do
  case "$name" in ''|'#'*) continue;; esac
  [ -z "${ONLY:-}" ] || [ "$name" = "$ONLY" ] || continue
  dir="$work/$name"; mkdir -p "$dir/app"; file="$dir/download"
  curl -fsSL --retry 3 -A "Mozilla/5.0 (Macintosh)" -o "$file" "$url" || { echo "SKIP $name: download failed"; continue; }
  if unzip -tq "$file" >/dev/null 2>&1; then ditto -xk "$file" "$dir/app"
  else
    mount="$dir/mnt"; yes | hdiutil attach "$file" -nobrowse -readonly -mountpoint "$mount" >/dev/null || { echo "SKIP $name: could not open"; continue; }
    ditto "$(find "$mount" -maxdepth 2 -name '*.app' -prune | head -1)" "$dir/app/$(basename "$(find "$mount" -maxdepth 2 -name '*.app' -prune | head -1)")"; hdiutil detach "$mount" -force >/dev/null
  fi
  found=$(find "$dir/app" -maxdepth 3 -name '*.app' -prune | grep -v __MACOSX | head -1)
  [ -n "$found" ] || { echo "SKIP $name: no app inside"; continue; }
  app="/Applications/$(basename "$found")"; sudo rm -rf "$app"; ditto "$found" "$app"; xattr -dr com.apple.quarantine "$app" 2>/dev/null
  version=$(defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null)
  runs=()
  for run in 0 1 2 3; do
    open -g "$app" || true; sleep "$wait"; left=$(tidy "$app"); sleep "$wait"
    read -r bytes count <<<"$(megabytes "$app")"
    [ $run = 1 ] && screencapture -x "shot-${name// /-}.png" 2>/dev/null
    echo "$name $version run $run: $((bytes / 1048576)) MB in $count process(es), $left window(s) left"
    [ $run -gt 0 ] && [ "$bytes" -gt 0 ] && runs+=("$bytes")
    quit "$app"
  done
  [ ${#runs[@]} -gt 0 ] || { echo "SKIP $name: it did not stay open"; continue; }
  median=$(printf '%s\n' "${runs[@]}" | sort -n | sed -n "$(((${#runs[@]} + 1) / 2))p")
  rows+=("$(python3 -c 'import json,sys; n,v,u,w,m,*r=sys.argv[1:]; print(json.dumps(dict(name=n,version=v,url=u,windows=int(w),mb=round(int(m)/1048576,1),runs=[round(int(x)/1048576,1) for x in r])))' "$name" "$version" "$url" "$left" "$median" "${runs[@]}")")
done < apps.tsv
printf '%s\n' "${rows[@]}" | python3 -c 'import json,sys,platform,datetime; print(json.dumps(dict(date=datetime.date.today().isoformat(),macOS=platform.mac_ver()[0],machine=platform.machine(),apps=sorted((json.loads(l) for l in sys.stdin if l.strip()),key=lambda a:a["mb"])),indent=1))' | tee "$out"
