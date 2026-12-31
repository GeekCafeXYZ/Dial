# Dial

A full-screen TV guide for Apple silicon Macs running macOS 14 or later. Tune into scheduled YouTube videos, jump to the current point in a show, restart a video, or browse live channels with a controller. Dial also supports Twitch, Xbox Remote Play and optional Stingray stations.

## Features
<img width="1512" height="982" alt="Screenshot 2026-12-29 at 11 03 17 PM" src="https://github.com/user-attachments/assets/903b25b1-e30f-407d-8833-403f756abfc4" />

>Twitch TV Live Streams in your TV Guide.
<img width="1512" height="982" alt="Screenshot 2026-12-29 at 11 06 43 PM" src="https://github.com/user-attachments/assets/9adf91f6-e0e8-4fa9-a0fc-19b1741cb194" />

>YouTube and Twitch live streams appear as channels in your guide. 
<img width="1512" height="982" alt="Screenshot 2026-12-29 at 11 13 53 PM" src="https://github.com/user-attachments/assets/3aec2a4a-cf88-453c-94f8-f8f0bc9455a4" />

>Dial brings you the latest and newest videos from your subs on youtube, creating category based channels from your favorite creators.

<img width="2560" height="1440" alt="Screenshot 2026-12-30 at 7 14 04 PM (2)" src="https://github.com/user-attachments/assets/18f5339b-90ec-419b-9eca-6258e34deb38" />

>Modern inspired Shaw Direct TV theme.


### Other Features
- Full gamepad support
- IPTV-ORG channels
- Adult Content Feeds for that authentic TV experience 😕


## Install

Download the [latest Dial app](https://github.com/GeekCafeXYZ/Dial/releases/latest), quit any older copy, unzip the archive and move Dial.app to Applications. These development builds are ad hoc signed and have no Apple notarization. macOS may block the first launch or request Keychain access after an upgrade.

Try the sample guide or follow [account setup and controls](README.txt). Each user supplies their own Google desktop OAuth configuration. No account credentials are distributed.

## Dial Channels

Channels 3–16 loop videos uploaded in the past seven days by your visible YouTube subscriptions. **Settings → Dial Channels** lets you turn each one on or off. All fourteen are on by default. Live streams start at 17 and regular subscriptions start at 100, even if you turn off some Dial channels.

| Channel | Name | Videos |
| --- | --- | --- |
| 3 | Dial Recents | All categories |
| 4 | Dial News | News & Politics or tagged news |
| 5 | Dial Blogs | People & Blogs |
| 6 | Dial Gaming | Gaming |
| 7 | Dial Film | Film & TV |
| 8 | Dial Auto | Autos |
| 9 | Dial Tech | Technology |
| 10 | Dial H&S | How-to & Style |
| 11 | Dial Music | Music |
| 12 | Dial Sports | Sports |
| 13 | Dial Docs | Education |
| 14 | Dial Entertainment | Entertainment |
| 15 | Dial Travel | Travel |
| 16 | Dial Pets | Pets & Animals |

## Channel shortcuts

Tap **View/Options** for the channel dialer or hold it for Settings. Use the D-pad and A to enter digits, then select Go. X deletes a digit, Y tunes and B cancels.

**View channel** opens the selected creator in the YouTube TV interface with the same remote controls as Discover.

Optional **Adult channels** are off by default. Adults can add a Pornhub channel name or URL in Settings. Delete Channel removes the listing from both the guide and Settings. Dial builds schedules at 9001–9999 from up to 300 publicly listed videos per channel. Dial caches titles and durations locally and refreshes each enabled channel weekly. **Refresh listings** updates immediately. Deleting a channel removes its cache. The separate browsing session stays in memory. Use **Open site** for site verification if required. Availability and embedded playback depend on the provider.

## Guide backups

Choose **Dial → Back Up Guide…** (⇧⌘B) to save YouTube channel listings as a property list. Use **Restore Guide from Backup…** (⇧⌘I) when the saved guide is empty. The file excludes account credentials, settings, and other services. The installed version appears in Settings.

## Updates

Install 0.9.40 or newer once to enable updates. Starting with 0.9.48, Dial checks at launch and hourly while open when automatic checks are enabled. Starting with 1.0.5, Dial asks before installing. Use the D-pad to select, A to confirm, or B to postpone. Choose Install & Restart to download the update and relaunch, or Remind Me Later to postpone. To check immediately, choose **Check for Updates…** in Settings or the Dial menu. Sparkle verifies the signed feed and archive. Publishing source alone does not update installed apps.

## Build and test

Install the macOS Command Line Tools, then run these commands from the repository root.

```sh
bash Source/build.sh
bash scripts/test.sh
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

## IPTV programme guides

Dial ships its own Apple silicon Node runtime, the epg-grabber engine and a pinned set of [IPTV-ORG provider adapters and channel mappings](https://github.com/iptv-org/epg/tree/4e38a820a2624d1f21d5ae2c04324853be5d4468). The build uses Git and npm with locked dependencies and disabled install scripts. The first build requires an internet connection. Users do not need to install Node. Only bundled code runs. Provider changes require a new build.

The background helper matches enabled channel IDs, checks up to three sources per match, and requests up to seven UTC calendar days, stopping at unavailable days. Community XMLTV listings fill gaps. Settings → IPTV-ORG shows progress. Refresh bypasses the four-hour cache. Coverage and provider availability vary. Providers see the requested schedule and client IP address. Cache files are local to the current Mac user.

Run these checks from the repository root after building. The integration test makes live CBC News Network guide requests and depends on provider availability.

```sh
swiftc Source/IPTV.swift Source/IPTVTests.swift -o .build/xml-test && .build/xml-test
swiftc Source/IPTV.swift Source/EPGIntegrationTests.swift -o .build/epg-test
.build/epg-test "$PWD/Dial.app"
```
