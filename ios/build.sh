#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/dist/ios"
app="$out/Studio.app"
mkdir -p "$app"
blood build studio --release --emit staticlib --emit-header "$out/Core.h" --target ios-sim-arm64 -o "$out/libStudio.a"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target arm64-apple-ios17.4-simulator -parse-as-library -import-objc-header "$out/Core.h" mac/Blood.swift ios/*.swift "$out/libStudio.a" -o "$app/Studio"
cp ios/Info.plist "$app/"
codesign -f -s - "$app"
for id in "$@"; do
  xcrun simctl install "$id" "$app"
  xcrun simctl launch --terminate-running-process "$id" dev.bloodnative.studio.mobile
done
