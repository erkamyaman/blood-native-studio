#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${BLOOD_NATIVE:?Set BLOOD_NATIVE to the pinned checkout}"
: "${BLOOD_ARCHIVE:?Set BLOOD_ARCHIVE to the macOS arm64 Blood 0.0.27 tar.gz}"
echo "cc95dee3f8a31e936fe7514a99278d6b0498cbb72079a117b37cb08515e1ce2a  $BLOOD_ARCHIVE" | shasum -a 256 -c -
./build.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/Blood Native Studio.app"
ditto "dist/Blood Native Studio.app" "$app"
res="$app/Contents/Resources"
rm "$res/paths" "$res/android-paths"
mkdir "$res/runtime" "$res/compiler"
git -C "$BLOOD_NATIVE" archive de33a32c107bd8bdddcf634cef0750146446350d LICENSE standalone packages blood scripts package.json examples/counter | tar -xf - -C "$res/runtime"
tar -xzf "$BLOOD_ARCHIVE" -C "$res/compiler"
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
