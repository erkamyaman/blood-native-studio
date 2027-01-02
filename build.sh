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
[[ -x "$compiler" ]] || fail "Install Blood 0.0.28 and add blood to PATH."
node=$(command -v node) || fail "Install Node.js 24 and add node to PATH."
"$node" -e 'process.exit(Number(process.versions.node.split(".")[0]) < 24 ? 1 : 0)' ||
  fail "Use Node.js 24 or later."
# Keep executable paths absolute when Studio is opened from Finder.
compiler="$(cd "$(dirname "$compiler")" && pwd -P)/$(basename "$compiler")"
node="$(cd "$(dirname "$node")" && pwd -P)/$(basename "$node")"
"$compiler" --version | grep -F 'blood 0.0.28 ' || fail "Select Blood 0.0.28."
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
"$compiler" build server.main --frozen -o "$app/Resources/studio-mcp"
codesign --force -s - "$app/Resources/studio-mcp"
"$compiler" build studio --emit staticlib --emit-header "$stage/Core.h" -o "$stage/libStudio.a"
cp mac/Info.plist "$app"
icons="$stage/Studio.iconset"
mkdir "$icons"
for size in 16 32 128 256 512; do
  sips -Z "$size" assets/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  sips -Z "$((size * 2))" assets/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Resources/Studio.icns"
mkdir -p "$app/MacOS/lib" "$stage/launch/vendor/lib"
cp launch/*.blood "$stage/launch/"
printf '%s\n' 'Workspace { members: ["launch"], toolchain: "0.0.28" }' > "$stage/workspace.blood"
host="$stage/launch/vendor/lib/libStudioHost.dylib"
xcrun swiftc -emit-library -module-name StudioHost -target arm64-apple-macosx15.0 \
  -import-objc-header "$stage/Core.h" mac/*.swift "$stage/libStudio.a" \
  -Xlinker -install_name -Xlinker @rpath/libStudioHost.dylib -o "$host"
codesign --force -s - "$host"
(cd "$stage" && "$compiler" build launch.main -o "$app/MacOS/Studio")
mv "$host" "$app/MacOS/lib/"
cp "$stage/Core.h" "$stage/libStudio.a" dist/
codesign --force -s - "$stage/$name"
codesign --verify --deep --strict "$stage/$name"
if [[ -e "dist/$name" ]]; then mv "dist/$name" "$stage/previous"; fi
mv "$stage/$name" dist/
printf 'Built %s\n' "$PWD/dist/$name"
