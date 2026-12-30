#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
fail() { echo "Studio build failed. $*" >&2; exit 1; }

[[ "$(uname -s)-$(uname -m)" == Darwin-arm64 ]] || fail "Use an Apple Silicon Mac."
runtime="${BLOOD_NATIVE:-../blood-native}"
[[ -x "$runtime/standalone/plasma" && -d "$runtime/blood/native" && -f "$runtime/packages/blood-native/bin/blood-native.mjs" ]] ||
  fail "Set BLOOD_NATIVE to a Blood Native checkout containing Plasma."
runtime="$(cd "$runtime" && pwd -P)"
compiler=$(command -v blood || true)
if [[ -z "$compiler" ]]; then compiler="$HOME/.blood/bin/blood"; fi
[[ -x "$compiler" ]] || fail "Install Blood 0.0.27 and add blood to PATH."
node=$(command -v node) || fail "Install Node.js 24 and add node to PATH."
"$node" -e 'process.exit(Number(process.versions.node.split(".")[0]) < 24 ? 1 : 0)' ||
  fail "Use Node.js 24 or later."
# Keep executable paths absolute when Studio is opened from Finder.
compiler="$(cd "$(dirname "$compiler")" && pwd -P)/$(basename "$compiler")"
node="$(cd "$(dirname "$node")" && pwd -P)/$(basename "$node")"
"$compiler" --version | grep -F 'blood 0.0.27 ' || fail "Select Blood 0.0.27."
xcrun --find swiftc >/dev/null || fail "Install Xcode."

mkdir -p dist
stage=$(mktemp -d "$PWD/dist/stage.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
name="Blood Native Studio.app"
app="$stage/$name/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
printf '%s\n' "$runtime" "$compiler" "$node" > "$app/Resources/paths"
printf '%s\n' "${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}" "${ANDROID_NDK_HOME:-}" \
  "${JAVA_HOME:-}" "${BUILD_TOOLS:-}" > "$app/Resources/android-paths"
pwd -P > "$app/Resources/studio-path"
"$compiler" build studio.main -o "$app/Resources/studio-core"
cp mac/Info.plist "$app"
xcrun swiftc -parse-as-library mac/*.swift -o "$app/MacOS/Studio"
codesign --force -s - "$stage/$name"
codesign --verify --deep --strict "$stage/$name"
if [[ -e "dist/$name" ]]; then mv "dist/$name" "$stage/previous"; fi
mv "$stage/$name" dist/
printf 'Built %s\n' "$PWD/dist/$name"
