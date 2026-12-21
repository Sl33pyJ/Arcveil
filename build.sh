#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=build/Arcveil.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/Arcveil.iconset
swiftc -O -target arm64-apple-macos15.0 Sources/*.swift -o "$app/Contents/MacOS/Arcveil"
swift Art/Icon.swift
iconutil -c icns build/Arcveil.iconset -o "$app/Contents/Resources/Arcveil.icns"
cp LICENSE NOTICE "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Arcveil</string>
<key>CFBundleName</key><string>Arcveil</string>
<key>CFBundleIdentifier</key><string>com.sl33pybuilds.Arcveil</string>
<key>CFBundleIconFile</key><string>Arcveil</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>5</string>
<key>CFBundleShortVersionString</key><string>0.5.0</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>NSAudioCaptureUsageDescription</key><string>Arcveil processes the audio of apps you connect to the mixer. Audio stays on this Mac.</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" build/Arcveil-0.5.0-arm64.zip
