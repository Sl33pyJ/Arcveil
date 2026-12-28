#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
if [[ ${SKIP_BUILD:-0} != 1 ]]; then bash build.sh; fi
sources=()
for file in Sources/*.swift; do [[ $file == Sources/main.swift ]] || sources+=("$file"); done
for test in ProductControls RouteRetention BufferLayouts CapturePolicy SetupGuideCheck; do
  swiftc -O -target arm64-apple-macos15.0 "${sources[@]}" "Tests/$test.swift" -o "build/test-$test"
  "build/test-$test"
done
for test in Signal TailResume RoomControls; do
  swiftc -O Sources/Space.swift Sources/Headphone.swift Sources/EarData.swift Sources/Reflection.swift "Tests/$test.swift" -o "build/test-$test"
  "build/test-$test"
done
python3 scripts/check-platforms.py
codesign --verify --deep --strict build/Arcveil.app
