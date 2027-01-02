#!/bin/zsh
# Builds Swaypad.app outside this drive: exFAT adds ._ files that break code signing.
# SIGN_ID="Developer ID Application: …" ./bundle.sh   signs for real. Without it the copy is ad hoc,
# and macOS may ask for Accessibility again after each build.
# ./bundle.sh --zip   also builds for Intel and Apple silicon and packs a download.
set -e
cd "${0:a:h}"
out=${SWAYPAD_BUILD:-~/Library/Caches/Swaypad-build}
release=0.4.0-alpha.4
zip=0; [[ "$1" == --zip ]] && zip=1
archs=()
(( zip )) && archs=(--arch arm64 --arch x86_64)
# Keep this machine's folder names out of what ships.
map=(-Xswiftc -file-prefix-map -Xswiftc "$PWD=app" -Xswiftc -file-prefix-map -Xswiftc "$out=build")
if ! ./build.sh -c release $archs $map; then
  (( zip )) || exit 1
  echo "Universal build failed; building for $(uname -m) only."
  archs=()
  ./build.sh -c release $map
fi
bin=$(swift build --scratch-path $out/spm -c release $archs --show-bin-path)
app=$out/Swaypad.app
rm -rf "$app"; mkdir -p "$app"/Contents/{MacOS,Helpers,Resources}
cp -X Info.plist "$app/Contents/"
cp -X "$bin/Swaypad" "$app/Contents/MacOS/"
cp -X "$bin/swaypad-hook" "$app/Contents/Helpers/"
# The command line tool. Built as swaypad-cli, since "swaypad" and "Swaypad" would collide.
cp -X "$bin/swaypad-cli" "$app/Contents/Helpers/swaypad"
# Debug entries name object files by their full path.
strip -S "$app/Contents/MacOS/Swaypad" "$app/Contents/Helpers/swaypad-hook" "$app/Contents/Helpers/swaypad"
set=$out/Swaypad.iconset; rm -rf $set; mkdir -p $set
"$app/Contents/MacOS/Swaypad" --render $out/shots
# The website draws the same profiles. Written only when they change.
cmp -s $out/shots/profiles.json ../site/data/profiles.json || cp -X $out/shots/profiles.json ../site/data/profiles.json
for s in 16 32 128 256 512; do
  sips -z $s $s $out/shots/icon.png --out $set/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) $out/shots/icon.png --out $set/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns $set -o "$app/Contents/Resources/Swaypad.icns"
codesign --force --options runtime --sign "${SIGN_ID:--}" "$app/Contents/Helpers/swaypad-hook"
codesign --force --options runtime --sign "${SIGN_ID:--}" "$app/Contents/Helpers/swaypad"
# The one entitlement lets the hardened app ask a terminal to select a tab; macOS still asks the user.
codesign --force --options runtime --entitlements Swaypad.entitlements --sign "${SIGN_ID:--}" "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
if (( zip )); then
  arch=$(uname -m); (( $#archs )) && arch=universal
  file=$out/Swaypad-$release-$arch.zip
  rm -f "$file"
  # No resource forks or extended attributes, so there are no ._ files inside.
  ditto -c -k --keepParent --norsrc --noextattr --noqtn --noacl "$app" "$file"
  if grep -r -a -q -F -e "$HOME/" -e "${PWD:h}/" "$app"; then echo "The app names folders on this Mac." >&2; exit 1; fi
  if zipinfo -1 "$file" | grep -E '(^|/)\._|__MACOSX' >/dev/null; then echo "The zip has ._ files in it." >&2; exit 1; fi
  echo "Packed $file ($arch)"
  shasum -a 256 "$file"
fi
