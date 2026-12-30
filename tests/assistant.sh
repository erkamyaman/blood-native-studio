#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for file in mac/*.swift; do
  sed '/^@main$/d' "$file" > "$work/${file##*/}"
done
xcrun swiftc -import-objc-header dist/Core.h dist/libStudio.a -parse-as-library "$work"/*.swift tests/AssistantTests.swift tests/DesignerTests.swift -o "$work/assistant"
"$work/assistant"
