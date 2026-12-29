#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
cd .build
version=2.11.1
sha=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
archive="Sparkle-$version.tar.xz"
if [ ! -f "$archive" ]; then
  curl -fLsS --retry 3 "https://github.com/sparkle-project/Sparkle/releases/download/$version/$archive" -o "$archive.part"
  mv "$archive.part" "$archive"
fi
echo "$sha  $archive" | shasum -a 256 -c -
rm -rf Sparkle
mkdir Sparkle
tar -xJf "$archive" -C Sparkle
codesign --verify --strict --deep Sparkle/Sparkle.framework
