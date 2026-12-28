#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/VoltBell.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/"{zh-Hans,en}.lproj
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.luckysuzhan.voltbell.macos</string>
<key>CFBundleIconFile</key><string>VoltBell.icns</string>
<key>CFBundleName</key><string>VoltBell</string>
<key>CFBundleExecutable</key><string>VoltBell</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>26</string>
<key>CFBundleShortVersionString</key><string>1.16</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>LSUIElement</key><true/>
<key>NSUserNotificationAlertStyle</key><string>banner</string>
</dict></plist>
PLIST
mkdir -p build/VoltBell.iconset
swift -module-cache-path "${TMPDIR:-/tmp}/VoltBell-SwiftCache-$UID" Icon.swift
iconutil -c icns build/VoltBell.iconset -o "$app/Contents/Resources/VoltBell.icns"
mkdir -p "$app/Contents/Helpers"
swiftc -parse-as-library -module-cache-path "${TMPDIR:-/tmp}/VoltBell-SwiftCache-$UID" -swift-version 5 -O AudioFallback.swift -o "$app/Contents/Helpers/VoltBellAudio"
codesign --force --sign - "$app/Contents/Helpers/VoltBellAudio"
codesign --verify --strict "$app/Contents/Helpers/VoltBellAudio"
swiftc -module-cache-path "${TMPDIR:-/tmp}/VoltBell-SwiftCache-$UID" -swift-version 5 -O Core.swift Playback.swift Sounds.swift main.swift -o "$app/Contents/MacOS/VoltBell"
rm -f "$app/Contents/Resources/Ocean-"{0,2,3,4}.wav
ditto Audio "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
