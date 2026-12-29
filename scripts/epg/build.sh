#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out="$PWD/Dial.app/Contents"
mkdir -p "$out/Helpers" "$out/Resources/EPG" .build/tools
cd .build
rev=4e38a820a2624d1f21d5ae2c04324853be5d4468
if [[ ! -f node.tar.gz ]]; then
  curl -fsSL --retry 3 https://nodejs.org/dist/v22.24.0/node-v22.24.0-darwin-arm64.tar.gz -o node.tar.gz
fi
echo '3c50870c74752340f1413be9b5005f1b1d71dbbe8e1a890a9425568614a75b5b  node.tar.gz' | shasum -a256 -c -
mkdir -p node
tar -xzf node.tar.gz -C node --strip-components=1
codesign --verify node/bin/node
export PATH="$PWD/node/bin:$PATH" npm_config_cache="$PWD/npmcache"
if [[ ! -d epg/.git ]]; then
  git init -q epg
  git -C epg fetch -q --depth 1 https://github.com/iptv-org/epg.git "$rev"
  git -C epg checkout -q --detach FETCH_HEAD
fi
test "$(git -C epg rev-parse HEAD)" = "$rev"
git -C epg diff --quiet HEAD --
cp ../scripts/epg/package*.json tools/
for dir in epg tools; do
  (cd "$dir"; npm ci --ignore-scripts --no-audit --no-fund --prefer-offline)
done
cp node/bin/node "$out/Helpers/DialEPG"
cp node/LICENSE "$out/Resources/EPG/Node-LICENSE.txt"
cp epg/LICENSE "$out/Resources/EPG/IPTV-ORG-LICENSE.txt"
node ../scripts/epg/bundle.cjs "$out/Resources/EPG"
