#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "dist/Blood Native Studio.app/Contents/Resources/studio-core" "$work/"
printf '%s\n' /runtime /compiler /node > "$work/paths"
sdk="$work/Test Android"
mkdir -p "$sdk/platform-tools" "$work/My App"
cat > "$sdk/platform-tools/adb" <<'ADB'
#!/bin/sh
[ "$1" = devices ] || exit 3
echo 'List of devices attached'
echo 'emulator-5554 device'
echo 'emulator-5556 offline'
echo 'emulator-5558 unauthorized'
echo 'emulator-other device'
echo 'phone device'
echo 'emulator-5560 device'
ADB
chmod +x "$sdk/platform-tools/adb"
printf '%s\n' "$sdk" "/Test NDK" /jdk 36.0.0 > "$work/android-paths"
xcrun swiftc mac/{Tasks,Android}.swift tests/AndroidTests.swift -o "$work/test"
env -u ANDROID_HOME -u ANDROID_NDK_HOME -u ANDROID_SDK_ROOT -u JAVA_HOME -u BUILD_TOOLS "$work/test"
