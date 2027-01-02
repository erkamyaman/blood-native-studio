#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -parse-as-library mac/LivePreview.swift tests/LivePreviewTests.swift -o "$work/preview"
"$work/preview"
xcrun swiftc -parse-as-library mac/DeviceInput.swift mac/Android.swift tests/DeviceInputTests.swift -o "$work/input"
"$work/input"
xcrun swiftc -parse-as-library -import-objc-header dist/Core.h dist/libStudio.a mac/Blood.swift mac/ProjectFiles.swift mac/Verify.swift mac/AgentConfig.swift tests/ToolTests.swift -o "$work/tools"
"$work/tools"
