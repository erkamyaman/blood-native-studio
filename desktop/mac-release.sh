#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${BLOOD_NATIVE:?Set BLOOD_NATIVE to the pinned checkout}"
./build.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/Blood Native Studio.app"
ditto "dist/Blood Native Studio.app" "$app"
res="$app/Contents/Resources"
rm "$res/paths" "$res/android-paths"
mkdir "$res/runtime"
git -C "$BLOOD_NATIVE" archive d40cfdca297fcbf9ca1675bc4c89c8c7d48e4b05 LICENSE standalone packages blood scripts package.json examples | tar -xf - -C "$res/runtime"
cp LICENSE "$res/"
cp assets/LICENSE "$res/Artwork-LICENSE"
codesign --force -s - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/Studio" --roundtrip
ditto -c -k --keepParent "$app" dist/Studio-macOS-arm64.zip
mkdir "$work/reset"
ditto -x -k dist/Studio-macOS-arm64.zip "$work/reset"
codesign --verify --deep --strict "$work/reset/Blood Native Studio.app"
"$work/reset/Blood Native Studio.app/Contents/MacOS/Studio" --roundtrip
