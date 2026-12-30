#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/sdk/platform-tools"
printf 'cabinbag\n' >"$work/plasma.name"
cat >"$work/sdk/platform-tools/adb" <<'ADB'
#!/bin/bash
case "$*" in
  "devices") echo 'emulator-5554 device'; echo 'USB1000 device';;
  "-s emulator-5554 shell getprop ro.kernel.qemu") echo 1;;
  "-s emulator-5554 emu rotate") echo OK;;
  "-s emulator-5554 shell pidof dev.bloodnative.plasma.cabinbag") echo 1234;;
  "-s emulator-5554 logcat -d --pid=1234 -t 200 -v threadtime") echo "app message";;
  "-s emulator-5554 exec-out screencap -p") echo "invalid image";;
  *) exit 42;;
esac
ADB
chmod +x "$work/sdk/platform-tools/adb"
xcrun swiftc -j 4 -import-objc-header dist/Core.h dist/libStudio.a mac/*.swift tests/DeviceToolTests.swift -o "$work/test"
ANDROID_HOME="$work/sdk" "$work/test" "$work" "$(cd "$work" && pwd -P | tr -d '\n' | shasum -a 256 | cut -c1-20)"
