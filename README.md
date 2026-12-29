# Dial

A full-screen TV guide for Apple silicon Macs running macOS 14 or later. Tune into scheduled YouTube videos, jump to the current point in a show, restart a video, or browse live channels with a controller. Dial also supports Twitch, Xbox Remote Play and optional Stingray stations.

## Install

Download the [latest Dial app](https://github.com/GeekCafeXYZ/Dial/releases/latest), quit any older copy, unzip the archive and move Dial.app to Applications. These development builds are ad hoc signed and have no Apple notarization. macOS may block the first launch or request Keychain access after an upgrade.

Try the sample guide or follow [account setup and controls](README.txt). Each user supplies their own Google desktop OAuth configuration. No account credentials are distributed.

## Updates

Install 0.9.40 or newer once to enable updates. Dial checks the latest GitHub Release daily and enables automatic updates by default. To check immediately, choose **Check for Updates…** in Settings or the Dial menu. Sparkle verifies the signed feed and archive. Publishing source alone does not update installed apps.

## Build and test

Install the macOS Command Line Tools, then run these commands from the repository root.

```sh
bash Source/build.sh
(cd Source && swift Tests.swift)
open Dial.app
```

The build downloads a checksum-pinned [Sparkle](https://github.com/sparkle-project/Sparkle) release and includes its license. Forks should replace SUFeedURL and SUPublicEDKey in Source/build.sh before distribution.

## Publish an update

Maintainers need the original private Ed25519 key stored outside the checkout. Back it up securely. Set DIAL_UPDATE_KEY to its file path if using a different location. Never commit the private key or OAuth configuration.

1. Increment both CFBundleShortVersionString and CFBundleVersion in Source/build.sh. Update README.txt, run tests and commit the changes.
2. Run the commands below with GitHub CLI authenticated. Use a new tag for each release. Keep the two generated assets together and publish as a stable release.

```sh
bash scripts/release.sh
version=$(plutil -extract CFBundleShortVersionString raw Dial.app/Contents/Info.plist)
git push origin main
gh release create "v$version" --target "$(git rev-parse HEAD)" --latest \
  --title "Dial $version" --generate-notes \
  ".build/release-$version/Dial-$version.zip" ".build/release-$version/appcast.xml"
```
