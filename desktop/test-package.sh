#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=$(node -p "require('./package.json').version")
zip=(../.build/desktop/Dial-"$version"-macOS-*.zip)
root=$(mktemp -d "$PWD/../.build/desktop/check.XXXXXXXX")
ditto -x -k "${zip[0]}" "$root"
app="$root/Dial.app"
codesign --verify --deep --strict "$app"
res="$app/Contents/Resources/app"
cp menu-qa.cjs "$res/"
sed -i '' 's/"main":"main.cjs"/"main":"menu-qa.cjs"/' "$res/package.json"
codesign --force --sign - "$app"
if [[ ${1:-} == --prepare ]]; then
  echo "$app"
  exit 0
fi
"$app/Contents/MacOS/Dial"
cat "$root/qa.log"
grep -q 'sign-in completed' "$root/qa.log"
