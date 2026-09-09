#!/bin/zsh
# Builds SwaypadProbe.app outside the exFAT volume (AppleDouble files break codesign there).
# STABLE_DR=1 signs with an identifier-only designated requirement so that a TCC grant has a
# chance to survive rebuilds. Dev machines only: any ad-hoc binary claiming this id would match.
set -euo pipefail
HERE=${0:A:h}
OUT="$HOME/Library/Caches/Swaypad-build"
APP="$OUT/SwaypadProbe.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$OUT/module-cache"
cp -X "$HERE/Info.plist" "$APP/Contents/Info.plist"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 -module-cache-path "$OUT/module-cache" \
  ${=EXTRA_SWIFTFLAGS:-} -o "$APP/Contents/MacOS/SwaypadProbe" "$HERE"/Sources/*.swift
xattr -cr "$APP"
if [[ "${STABLE_DR:-0}" == 1 ]]; then
  codesign --force --sign - -r='designated => identifier "app.swaypad.probe"' "$APP"
else
  codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"
echo "$APP"
