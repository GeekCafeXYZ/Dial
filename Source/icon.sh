#!/bin/bash
set -eu
cd "$(dirname "$0")"
dir=$(mktemp -d)
icons="$dir/Dial.iconset"
mkdir "$icons"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Dial.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size*2))" "$((size*2))" Dial.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
swift -module-cache-path /tmp/dial-swift-cache PackIcon.swift "$icons"
