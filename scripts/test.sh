#!/bin/bash
set -eu
cd "$(dirname "$0")/../Source"
build=../.build/tests
mkdir -p "$build"
runcheck(){
  testname="$1"; shift
  echo "$testname"
  swiftc -module-cache-path /tmp/dial-swift-cache "$@" "$testname.swift" -o "$build/$testname"
  "$build/$testname"
}
swift -module-cache-path /tmp/dial-swift-cache Tests.swift
swift -module-cache-path /tmp/dial-swift-cache XboxTests.swift
../.build/node/bin/node AdultPlaybackTests.js
../.build/node/bin/node FeedVolumeTests.js
../.build/node/bin/node AdultListingsTests.js
runcheck AdultListingTests AdultListings.swift YouTubeTV.swift
runcheck GuideBackupTests DialPreferences.swift
../.build/node/bin/node RumbleTests.js
../.build/node/bin/node RumblePlaybackTests.js
runcheck RumblePlaybackTests Rumble.swift
../.build/node/bin/node TVQualityTests.js
runcheck TVPageTests YouTubeTV.swift AdultListings.swift
runcheck AccountTests Account.swift DialPreferences.swift
runcheck StartupTests Account.swift DialPreferences.swift
runcheck ManagementTests -D MOCK_MANAGEMENT Account.swift DialPreferences.swift
runcheck TwitchTests -D MOCK_MANAGEMENT Account.swift DialPreferences.swift Twitch.swift
runcheck GuideScaleTests GuideScale.swift
runcheck PadTests Gamepad.swift
runcheck IPTVTests IPTV.swift
runcheck XboxNavigationTests Xbox.swift DialPreferences.swift
for js in *.js *.cjs ../scripts/epg/*.cjs; do ../.build/node/bin/node --check "$js"; done
for script in *.sh ../scripts/*.sh ../scripts/epg/*.sh; do bash -n "$script"; done
echo "All offline checks passed."
