#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=build/Arcveil.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/Arcveil.iconset
mkdir -p "$app/Contents/Frameworks"
clang -std=c11 -D_DEFAULT_SOURCE -O3 -fopenmp-simd -ffp-contract=fast -fno-math-errno -dynamiclib Core/Spatial.c -o "$app/Contents/Frameworks/libArcveilSpatial.dylib"
codesign --force --sign - "$app/Contents/Frameworks/libArcveilSpatial.dylib"
cp Core/Data/kemar.head "$app/Contents/Resources/"
cp Core/NOTICE.txt "$app/Contents/Resources/Headphone-NOTICE.txt"
cp Core/Upstream/LICENSE "$app/Contents/Resources/Headphone-LICENSE.txt"
cp Core/Upstream/MIT-KEMAR-HRTF.txt "$app/Contents/Resources/"
swiftc -O -target arm64-apple-macos15.0 Sources/*.swift -o "$app/Contents/MacOS/Arcveil"
swift Art/Icon.swift
iconutil -c icns build/Arcveil.iconset -o "$app/Contents/Resources/Arcveil.icns"
cp LICENSE NOTICE "$app/Contents/Resources/"
cp Themes/monkeytype.json "$app/Contents/Resources/"
cp Themes/NOTICE.txt "$app/Contents/Resources/Monkeytype-NOTICE.txt"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Arcveil</string>
<key>CFBundleName</key><string>Arcveil</string>
<key>CFBundleIdentifier</key><string>com.sl33pybuilds.Arcveil</string>
<key>CFBundleIconFile</key><string>Arcveil</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>14</string>
<key>CFBundleShortVersionString</key><string>0.11.0</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Arcveil controls only the music player you choose. Enable the music widget to use playback controls.</string>
<key>NSAudioCaptureUsageDescription</key><string>Arcveil processes the audio of apps you connect to the mixer. Audio stays on this Mac.</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" build/Arcveil-0.11.0-arm64.zip
