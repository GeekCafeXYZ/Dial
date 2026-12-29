#!/bin/bash
set -eu
cd "$(dirname "$0")"
d=../Dial.app/Contents
mkdir -p "$d/MacOS" "$d/Resources"
swiftc -module-cache-path /tmp/dial-swift-cache -O main.swift GuideScale.swift Twitch.swift Account.swift Gamepad.swift Xbox.swift YouTubeTV.swift -o "$d/MacOS/Dial"
cp guide.html ca_stingray.m3u Xbox.js XboxPlayback.js Dial.icns "$d/Resources/"
if test -f DesktopClient.json; then cp DesktopClient.json "$d/Resources/"; fi
cat > "$d/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>GCSupportsControllerUserInteraction</key><true/>
<key>GCSupportedGameControllers</key><array><dict><key>ProfileName</key><string>ExtendedGamepad</string></dict><dict><key>ProfileName</key><string>MicroGamepad</string></dict></array>
<key>CFBundleIconFile</key><string>Dial.icns</string>
<key>CFBundleExecutable</key><string>Dial</string>
<key>CFBundleName</key><string>Dial</string>
<key>CFBundleIdentifier</key><string>ca.dforward.dial</string>
<key>CFBundleShortVersionString</key><string>0.9.39</string>
<key>CFBundleVersion</key><string>50</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
codesign -s "${DIAL_SIGN_IDENTITY:--}" --force ../Dial.app
