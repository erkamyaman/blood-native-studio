#!/bin/sh
# Exercise the native document model separately from Studio's release dependencies.
set -eu
source_dir=${1:?Supply a trusted Blood source checkout at 04b78875 or later}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
cp -R "$source_dir/pkg" "$source_dir/std" "$temp/"
cp -R "$(dirname "$0")/upstream-editor" "$temp/probe"
cd "$temp"
echo 'Workspace { members: ["std", "pkg/**", "probe"] }' >workspace.blood
blood test studio_probe
