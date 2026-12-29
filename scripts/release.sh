#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
key=${DIAL_UPDATE_KEY:-"$PWD/../.dial-private/dial-update.key"}
[[ -r "$key" ]] || { echo 'Set DIAL_UPDATE_KEY to the private signing key file.' >&2; exit 1; }
[[ ! -e Source/DesktopClient.json ]] || { echo 'Remove local OAuth configuration before packaging.' >&2; exit 1; }
mkdir -p .build
if [[ -e Dial.app ]]; then mv Dial.app "$(mktemp -d .build/previous.XXXXXXXX)/"; fi
bash Source/build.sh
codesign --verify --deep --strict Dial.app
version=$(plutil -extract CFBundleShortVersionString raw Dial.app/Contents/Info.plist)
out=".build/release-$version"
[[ ! -e "$out" ]] || { echo "Move $out aside before rebuilding." >&2; exit 1; }
mkdir "$out"
zip="$out/Dial-$version.zip"
ditto -c -k --sequesterRsrc --keepParent Dial.app "$zip"
bin=.build/Sparkle/bin
plist=Dial.app/Contents/Info.plist
build=$(plutil -extract CFBundleVersion raw "$plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$plist")
bundle=$(plutil -extract CFBundleIdentifier raw "$plist")
sig=$("$bin/sign_update" --ed-key-file "$key" -p "$zip")
swift -module-cache-path .build/swift-cache scripts/verify.swift "$zip" "$sig" "$(plutil -extract SUPublicEDKey raw "$plist")"
feed="$out/appcast.xml"
cat > "$feed" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Dial</title>
    <sparkle:bundleIdentifier>$bundle</sparkle:bundleIdentifier>
    <item>
      <title>Dial $version</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/GeekCafeXYZ/Dial/releases/download/v$version/Dial-$version.zip" length="$(stat -f %z "$zip")" type="application/octet-stream" sparkle:edSignature="$sig"/>
    </item>
  </channel>
</rss>
XML
"$bin/sign_update" --ed-key-file "$key" "$feed"
"$bin/sign_update" --verify --ed-key-file "$key" "$feed"
xmllint --noout "$feed"
echo "Verified release in $out"
