#!/bin/bash
set -eu
cd "$(dirname "$0")"
bash ../scripts/sparkle.sh
d=../Dial.app/Contents
mkdir -p "$d/Frameworks"
mkdir -p "$d/MacOS" "$d/Resources"
swiftc -target arm64-apple-macosx14.0 -module-cache-path /tmp/dial-swift-cache -O -F ../.build/Sparkle -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks main.swift DialPreferences.swift IPTV.swift GuideScale.swift Twitch.swift Rumble.swift Account.swift Gamepad.swift Xbox.swift YouTubeTV.swift AdultListings.swift -o "$d/MacOS/Dial"
bash ../scripts/epg/build.sh
# Bundle the category lookup so the guide can be filtered offline.
curl -fsSL --retry 3 https://iptv-org.github.io/api/channels.json -o ../.build/channels.json
../.build/node/bin/node -e '
const entries=require("../.build/channels.json").filter(c=>c.id && c.categories?.length)
if(!entries.length) throw Error("Empty IPTV-ORG channel directory")
process.stdout.write(JSON.stringify(Object.fromEntries(entries.map(c=>[c.id,c.categories]))))
' > "$d/Resources/categories.json"
sips -Z 160 Dial.png --out ../.build/direct-icon.png >/dev/null
# The guide runs under an HTTPS base URL. Inline the channel artwork for offline use.
../.build/node/bin/node -e '
const fs=require("fs")
const brand=fs.readFileSync("../.build/direct-icon.png").toString("base64")
const icons=fs.readFileSync("DialChannels.png").toString("base64")
process.stdout.write(fs.readFileSync("guide.html","utf8").replace("url(Dial.png)","url(data:image/png;base64,"+brand+")").replace("url(DialChannels.png)","url(data:image/png;base64,"+icons+")"))
' > "$d/Resources/guide.html"
cp Rumble.js TVQuality.js AdultPlayback.js ca_stingray.m3u Xbox.js XboxPlayback.js Dial.icns "$d/Resources/"
rm -rf "$d/Frameworks/Sparkle.framework"
ditto ../.build/Sparkle/Sparkle.framework "$d/Frameworks/Sparkle.framework"
cp ../.build/Sparkle/LICENSE "$d/Resources/Sparkle-LICENSE.txt"
rm -f "$d/Resources/DesktopClient.json"
if test -f DesktopClient.json; then cp DesktopClient.json "$d/Resources/"; fi
cat > "$d/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
<key>GCSupportsControllerUserInteraction</key><true/>
<key>GCSupportedGameControllers</key><array><dict><key>ProfileName</key><string>ExtendedGamepad</string></dict><dict><key>ProfileName</key><string>MicroGamepad</string></dict></array>
<key>CFBundleIconFile</key><string>Dial.icns</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleExecutable</key><string>Dial</string>
<key>CFBundleName</key><string>Dial</string>
<key>CFBundleIdentifier</key><string>ca.dforward.dial</string>
<key>CFBundleShortVersionString</key><string>1.0.34</string>
<key>CFBundleVersion</key><string>95</string>
<key>SUFeedURL</key><string>https://github.com/GeekCafeXYZ/Dial/releases/latest/download/appcast.xml</string>
<key>SUPublicEDKey</key><string>uzt30O6cUV2BQ0Y5B2B9vBLY69Y/n18QJLjdBFdNPeQ=</string>
<key>SUEnableAutomaticChecks</key><true/>
<key>SUScheduledCheckInterval</key><integer>3600</integer>
<key>SUAllowsAutomaticUpdates</key><false/>
<key>SUAutomaticallyUpdate</key><false/>
<key>SURequireSignedFeed</key><true/>
<key>SUVerifyUpdateBeforeExtraction</key><true/>
<key>CFBundlePackageType</key><string>APPL</string>
</dict>
</plist>
PLIST
codesign -s "${DIAL_SIGN_IDENTITY:--}" --force ../Dial.app