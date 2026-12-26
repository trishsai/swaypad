#!/bin/zsh
# Builds "Swaypad Test.app" outside the exFAT volume (AppleDouble files break codesign there).
# The bundle is built and signed in a temporary folder, then swapped into place in one step,
# so a half-built app is never at the final path.
#
# Signing is ad-hoc with an identifier-only designated requirement (STABLE_DR, on by default
# here) so an Accessibility grant has a chance to survive rebuilds. Dev machines only: any
# ad-hoc binary claiming this identifier would match. STABLE_DR=0 turns it off.
set -euo pipefail
HERE=${0:A:h}
OUT="$HOME/Library/Caches/Swaypad-build"
APP="$OUT/Swaypad Test.app"
mkdir -p "$OUT/module-cache"
TMP=$(mktemp -d "$OUT/zones-build.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
NEW="$TMP/Swaypad Test.app"
mkdir -p "$NEW/Contents/MacOS"
cp -X "$HERE/Info.plist" "$NEW/Contents/Info.plist"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 -module-cache-path "$OUT/module-cache" \
  -o "$NEW/Contents/MacOS/SwaypadTest" "$HERE"/Sources/*.swift
xattr -cr "$NEW"
if [[ "${STABLE_DR:-1}" == 1 ]]; then
  codesign --force --sign - -r='designated => identifier "app.swaypad.test"' "$NEW"
else
  codesign --force --sign - "$NEW"
fi
codesign --verify --strict "$NEW"
if [[ -d "$APP" ]]; then
  # renamex_np with RENAME_SWAP exchanges the two folders atomically.
  python3 -I -c 'import ctypes,sys
libc = ctypes.CDLL(None, use_errno=True)
if libc.renamex_np(sys.argv[1].encode(), sys.argv[2].encode(), 2) != 0:
    sys.exit("swap failed, errno %d" % ctypes.get_errno())' "$NEW" "$APP"
else
  mv "$NEW" "$APP"
fi
echo "$APP"
