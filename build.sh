#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
runtime="$(cd "${BLOOD_NATIVE:?Set BLOOD_NATIVE to your Blood Native checkout}" && pwd)"
test -x "$runtime/standalone/plasma"
compiler=$(command -v blood)
"$compiler" --version | grep -F 'blood 0.0.27 '
mkdir -p dist
app="$PWD/dist/Blood Native Studio.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
printf '%s\n%s\n' "$runtime" "$compiler" > "$app/Resources/paths"
command -v node >> "$app/Resources/paths"
blood build studio.main -o "$app/Resources/studio-core"
cp mac/Info.plist "$app"
xcrun swiftc -parse-as-library mac/*.swift -o "$app/MacOS/Studio"
codesign --force -s - "$app/.."
