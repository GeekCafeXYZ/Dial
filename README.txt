Dial 1.0.34 • Apple silicon Mac

Settings → Rumble → Sign in to Rumble imports followed channels. Rumble channels follow the YouTube channels in both guide styles. Select Rumble to see only those channels, or use their category tabs. Dial uses the most common category among the three latest eligible uploads and places unclassified channels in Other. Shorts and restricted uploads are excluded. Active public broadcasts appear in Live now and Rumble on channels 17–99. Dial checks followed channels every two minutes and when you select Check live. Clicking 'Check live' now also scans Rumble for live broadcasts.

Dial refreshes Rumble every six hours while running. Use Sync now for an immediate refresh. Disconnect clears the Rumble session and local listings on this Mac. It leaves your follows on Rumble intact.

In Discover, press Y or choose Window → YouTube TV Playback Resolution to see the decoded video dimensions. Available quality depends on the video, device and YouTube player.

Settings → Guide style switches between Dial Guide (default) and Shaw Direct. The Dial Direct layout shows a 90-minute timetable beside the video preview. Dial remembers the selection.

Quit any earlier Dial build before opening Dial.app. This is a locally signed development build. Google registration is not included. Sample channels work without registration.

GUIDE BACKUP
Choose Dial → Back Up Guide… (⇧⌘B) to save YouTube listings to a .plist file. Restore Guide from Backup… (⇧⌘I) imports them into an empty guide. Account credentials, settings and listings from other services are excluded.

CHANNEL SHORTCUTS
Type a number or use the controller dialer. Missing numbers tune to the nearest available channel. Ties go to the lower number.
View channel opens a subscribed creator in the YouTube TV interface using the Discover sign-in and remote controls. Use View, Menu or Escape to return. Press View again to open the dialer.
Settings → Adult channels is off by default. Adults can enter a Pornhub channel name or its /channels/ URL to add a scheduled channel at 9001–9999. Existing names are imported automatically. Dial reads up to 300 video titles and durations per channel and refreshes them weekly while enabled. Refresh listings checks immediately. The guide marks each programme with an ADULT badge. Choose Play to retry a stalled player. If verification is required, use Open site and return to retry.
Select once for a preview and again for fullscreen. Restart and Go live use the scheduled programme. Dial fits the embedded player to the preview or fullscreen area and hides its playback toolbar. Site access, autoplay and seeking depend on the provider. Dial keeps channel names and numbers on this Mac. Video listings are stored locally until the channel is deleted. The isolated browsing session is temporary. Adult channels do not automatically resume on launch. Turning the section off hides them and retains the names.

SETTINGS
IPTV logos use a slate background with edge contrast. Both YouTube management rows use the same red styling.
If Twitch rejects renewal, open Settings → Manage Twitch and choose Reconnect Twitch. If Dial reports a client configuration issue, confirm that the Twitch app is registered as Public and enter its public Client ID. Never enter a client secret.
YouTube → Subscription categories lets you search your subscriptions and assign a guide category on this Mac. Automatic restores video-based categories. This does not change YouTube.
IPTV-ORG → Update guide refreshes playlists and programme data. Last updated shows the last successful data update. Hide channels with unavailable schedules is off by default. It takes effect after the guide finishes, pauses during incomplete updates and restores stations as programmes start. Stream checks and manual hides are separate.
Twitch automatically retries temporary renewal failures and checks Keychain for newer credentials before renewing. Invalid or revoked refresh tokens still require activation.

ONE-TIME DEVELOPER SETUP
1. Create a project called Dial at https://console.cloud.google.com/projectcreate and select it in the project selector.
2. Enable YouTube Data API v3 at https://console.cloud.google.com/apis/library/youtube.googleapis.com
3. Open https://console.cloud.google.com/auth/overview and choose Get started if prompted. Set the app name to Dial, enter your support and contact email, and choose External for a personal Google account.
4. Under Audience, keep Testing and add your Google account and any testers under Test users. Under Data Access, choose Add or remove scopes, select https://www.googleapis.com/auth/youtube.readonly and save.
5. Open https://console.cloud.google.com/auth/clients and choose Create client → Desktop app. Name it Dial Mac, create it and download the JSON immediately. Keep the file private. Do not send your credentials in chat.
6. In Dial, click Settings → First-time developer setup → Choose Google client JSON. Select that file. This stores the configuration for your Mac user in Keychain.
7. Click Sign in with Google in the panel. Select the account that owns your subscriptions and approve read-only YouTube access in your default browser. Return to Dial. The app automatically fetches your subscriptions, including private ones, and creates the guide. The login is for the guide, separate from the embedded YouTube player.

USING DIAL
Dial remembers the grant using the Mac Keychain and automatically syncs on launch. Testing grants normally expire after seven days. Sign in again when prompted. Settings → Sync now checks for new subscriptions and videos. If you are watching something, choose My guide after sync to switch to the updated lineup. Sign out clears the saved guide and local login. To revoke the Google grant visit https://myaccount.google.com/connections

Click a channel to tune in, Restart to play from the beginning or Go live to rejoin the schedule. Dial schedules up to 30 recent eligible regular videos per channel. When no embeddable videos are available, Dial can use the YouTube watch page for regular uploads. Importing many channels can take time and consumes your project's API quota. Playback can be affected by ads, buffering and regional restrictions.

DISTRIBUTION
The file picker configures one Mac user. For a developer-configured build, place the installed desktop client JSON at Source/DesktopClient.json before running bash build.sh in Source. The file will be embedded and readable in the resulting application. Only use a desktop client designed for installed apps. Never include user tokens or web server credentials. For a public release, prepare Google verification, privacy disclosures and Apple signing/notarization. This archive contains no credentials.

TESTS (from Source with Apple command line tools)
swift Tests.swift
swiftc DialPreferences.swift Account.swift AccountTests.swift -o /tmp/DialAccountTests && /tmp/DialAccountTests

GAMEPAD
Dial accepts macOS Game Controller input when its window is active. Check for your controller name beside Dial. The white outline shows where Select will act. Depending on your controller and macOS button mapping, face buttons may follow position rather than the printed label.
D-pad or left stick — move between channels, shows and controls. Hold to repeat.
A — preview the selected channel in the guide. Press A again on that channel for video only. In video-only mode, A toggles playback.
B — close the panel, return to the fullscreen guide or return to the current channel and time.
X / Y — restart / go live.
L / R — cycle guide categories. While watching fullscreen, switch channels within the selected category.
ZL / ZR — jump a page in the guide.
Menu (+) — toggle between video and guide. Tap View or Options (−) for the channel dialer, or hold it for Settings.
In the dialer use the D-pad and A to enter digits and select Go. X deletes a digit, Y tunes and B cancels. The dialer works in the guide and fullscreen.
Right stick click — play or pause.
Use your keyboard for text entry and the browser for Google sign-in.
Run gamepad repeat checks in Source with swiftc Gamepad.swift PadTests.swift -o /tmp/DialPadTests && /tmp/DialPadTests
YouTube playback controls are hidden in this build. Use Play or Pause above the video, or press the right stick. YouTube may still display branding and video information.
Dial opens fullscreen. Select a channel to preview, then select it again to hide Dial controls. B, Escape or Menu (+) restores the fullscreen guide. Menu (+) reopens the current video. YouTube may briefly display its own overlays.

GUIDE CONTROLS
Press A once to preview, then A on the same channel to watch without the guide. Press B to return. Press left on a channel name to reach the action buttons.
CC Auto starts with YouTube’s preference. Click CC or press the left stick (L3) to toggle subtitles. Dial saves the choice on this Mac. Availability and live switching depend on the embedded player and its caption tracks.
Hide channel affects only this Mac. To restore, open Settings, expand Hidden channels and choose Show.
IN-APP UNSUBSCRIBE
Open Settings → In-app unsubscribe → Enable with Google. Choose the same YouTube account in your browser. Setup changes no subscriptions. The separate youtube.force-ssl permission grants broader YouTube management capabilities than unsubscribe alone. Dial uses this permission only for verification and unsubscribing. It keeps the refresh token in macOS Keychain until you forget it or sign out. Google can expire or revoke the grant, particularly during testing. If Google blocks this scope, add https://www.googleapis.com/auth/youtube.force-ssl in Google Auth Platform → Data Access for your project.

Once enabled, select Unsubscribe. Dial checks the subscription under both grants and shows a native confirmation with the channel name. Cancel is selected by default. Use the D-pad to switch choices, A to confirm or B to cancel. Only a confirmed YouTube success removes the channel locally. Forget permission on this Mac clears local access. For Google-side revocation visit https://myaccount.google.com/connections.

Offline tests in Source use mocked responses and in-memory credentials:
swiftc -D MOCK_MANAGEMENT DialPreferences.swift Account.swift ManagementTests.swift -o /tmp/DialManagementTests && /tmp/DialManagementTests


SHORTS FILTER
Dial uses each channel’s regular Videos playlist where available. Older cached entries and fallback uploads that cannot be classified are eligible only if longer than 180 seconds. A sync can restore shorter standard videos from a regular playlist. If the first page of regular uploads has no playable videos, Dial checks up to 200 uploads. Channels with regular uploads but no playable items stay in the guide with a link to YouTube. Channel surfing skips these rows. The regular playlist ID convention is unofficial and may change.

CHANNEL CATEGORIES
Dial starts on All Channels. In the guide, L and R cycle through populated categories and wrap around. You can also click a category or the arrows beside the category strip. B clears a search first, then returns to All Channels. Browsing categories leaves the current preview playing. Select a row to tune, then select it again for video-only playback. B returns to the same category.

Category filters apply to whole channels. The schedule stays the same across categories. Dial groups channels by the most common YouTube video category among recent regular uploads. A secondary category appears if at least 30% of the videos and at least two uploads match. Before the first updated sync, Dial estimates categories from channel names and titles. Hidden channels and channels without regular videos do not appear.

LIVE STREAMS · CHANNELS 17–99
While signed in, Dial checks subscribed creators for current broadcasts. Only streams YouTube reports as live and embeddable appear. The regular schedule starts at 100 and remains separate. Empty slots are skipped. Up to 83 creators can appear, with one stream per creator. Each keeps its assigned slot during that broadcast for the session.

Use Live now in the category strip for live broadcasts only. Press A to preview, then A again for video only. Go live reloads the broadcast at its live edge. Restart is disabled for broadcasts. When a broadcast ends, Dial removes it and returns viewers to the guide. Hiding or unsubscribing affects the creator's live and regular listings.

Dial uses saved subscriptions independently of subscription sync. A successful automatic full guide sync is reused for 24 hours. Settings → Sync now forces a fresh sync. Live discovery runs about every 2 hours and 6 minutes for 384 subscriptions. The interval increases for larger lineups. Click Check live or the live count to scan sooner. A manual check always starts a new scan when idle, even after a guide quota error. Dial checks known live IDs first and saves new discoveries in batches. Recent live rows are saved locally and revalidated on startup. When YouTube reports a daily quota limit, cached rows show the last check time. Dial automatically retries live discovery after midnight Pacific when open. Sign out clears the live cache. Each full scan uses YouTube API quota. Dial checks the 12 most recent entries in each subscribed creator’s live playlist and verifies status via video details. This playlist convention is unofficial. Older continuous streams and unannounced broadcasts between scans may be missed. Known live and imminent broadcasts are rechecked every two minutes while Dial runs.

Orange channels • Dial 0.9.18
When all checked regular uploads have embedding disabled, Dial schedules up to 30 videos using YouTube’s watch page. Select once to play in the guide and again for fullscreen, just like regular channels. Use B or Escape to return to a player-sized preview in the guide, then select the channel again to expand the preview. Use the Window menu to toggle macOS fullscreen deliberately.
YouTube controls captions, playback, ads and sign-in in this temporary web view. YouTube may require interaction. Go live requests the current schedule offset. Restart requests the beginning. The schedule continues during ads and pauses. After Restart, YouTube controls what happens when playback ends.


XBOX REMOTE PLAY · CHANNEL 02
Select the green Xbox Remote Play row under All Channels or Gaming, or press Command-2. Dial opens https://www.xbox.com/remoteplay in a separate web view and stops YouTube playback. Enable Remote features on your Xbox. Sign in on the Microsoft page using your console account. Dial uses persistent website storage and does not read your password. Microsoft may require sign-in again.
Dial attempts to activate a single matching connection button on Xbox's console page. If multiple consoles appear, choose yours. When Dial can identify the name from the selected console card it remembers the name locally. Xbox → Forget Preferred Console clears the choice. Microsoft controls the page and may change the interface or require a manual connection. No automated sign-in or confirmation of permission prompts.
Press Esc or hold View and Menu together for 1.2 seconds to return to the guide. The Xbox menu also provides Return to Guide. B stays available for gameplay. Xbox use is independent of the YouTube API quota.

0.9.11 • Microsoft sign-in
Xbox and Microsoft authentication use a single Dial window. Login pages share the Xbox browser session. If sign-in lands on the Xbox homepage, Dial attempts to return to Remote Play once. Xbox → Retry Remote Play opens Remote Play again without clearing the Xbox session. Esc and View + Menu close the Xbox session view and return to Dial. Microsoft controls authentication and may require a fresh sign-in.


Live search during quota errors
When standard live discovery reaches the YouTube Data API quota, Dial tries YouTube's separate search.list allowance. Dial requests live, embeddable videos from exact subscribed channel IDs. It prioritizes recent broadcasters and likely live creators. The first pass checks up to 24 creators, then smaller groups as the remaining allowance permits. Search cannot cover every subscription each day. The time shown on a search result is its check time.
To prioritize a channel, type its name in Find a channel and click the live button beside Find a channel. Dial checks up to five matching creators. Search reserves the last ten of its 100 daily calls for filtered checks. Actual availability depends on the project quota shared with other users. Normal discovery returns after the daily reset.

YouTube on TV
Select YouTube at the top right next to Settings to open YouTube’s television interface fullscreen in Dial. The TV app uses a separate sign-in from the guide. Follow the on-screen prompts for your account. Use the D-pad or left stick to move, A to select, B for YouTube Back, and Menu or Escape to return to the Dial guide. The Window menu also includes Return from YouTube. Opening YouTube stops the guide’s current video. Dial keeps the guide selection and filter.

0.9.14 • YouTube on TV uses the Tizen 10.0 browser profile. Playback still uses macOS WebKit. The YouTube sign-in store is unchanged.

0.9.15 • Tune to a subscription to save it on this Mac. Dial starts at the current guide time. Xbox and live streams leave that choice intact. Switching apps keeps connected Xbox media active while Dial stays open. Sleep and disconnection can interrupt playback.

0.9.16 • Orange channels fit the YouTube watch player to the guide preview and expanded view, retaining player controls and the original video aspect ratio.

0.9.17 • Glass styling for the guide, playback controls, and settings. Supports Reduce Motion and Reduce Transparency. Fullscreen video stays edge to edge.

TWITCH LIVE CHANNELS • 0.9.20
1. Open Settings → Manage Twitch. Register a public client once at https://dev.twitch.tv/console/apps using a unique name and http://localhost for the redirect URL. Copy the Client ID under Manage. Never enter a secret.
2. Enter the public ID in Dial, choose Connect Twitch, and open https://www.twitch.tv/activate to enter the displayed code and approve access to follows and subscriptions. Keep the code private. Return to Dial.
3. Live follows appear in purple under All Channels, Live now and Twitch. For subscriptions only, enable the paid filter. Add up to 20 additional usernames for subscriptions to channels you do not follow. Choose Apply and refresh. Twitch checks subscription status per broadcaster.
4. The live guide shares 83 slots across both services. Twitch updates every two minutes and on manual live checks. A previews, A again expands, B returns. Use the Twitch player's own controls for audio and captions. Authorization for the guide does not sign you into the Twitch player.
5. Tokens are stored in macOS Keychain. Disconnect removes the local login. To revoke access at Twitch visit https://www.twitch.tv/settings/connections.

Simulated Twitch checks from Source
swiftc -D MOCK_MANAGEMENT DialPreferences.swift Account.swift Twitch.swift TwitchTests.swift -o /tmp/DialTwitchTests && /tmp/DialTwitchTests

0.9.22 • Xbox loading screen, controller label alignment, dark Sync text, and Twitch creator profile images.

0.9.23 • Clipped the preview artwork to its rounded edges and separated the timetable from the scrolling channel rows.

0.9.24 • YouTube on TV fills the Dial window independently of the guide. The TV browser profile now includes an explicit Chrome version for site compatibility. The rendering engine remains macOS WebKit. Your existing TV sign-in store is retained.

0.9.25 • Settings → Guide size. Auto enlarges the guide on external displays, including 1080p, 1440p and 4K TVs. Compact shows more channels. Large uses the TV layout on any display. Extra large increases text and controls further when space allows. The selection is saved on this Mac. Xbox and YouTube TV keep their own layouts.

0.9.26 • Guide search, live count and time navigation are in the top-right header.

0.9.27 • Type a channel number on the keyboard or keypad. Press Return to tune immediately or pause for 1.1 seconds. Backspace edits the number. Escape cancels pending entry. Guide tuning stays in the preview, and fullscreen tuning stays fullscreen. Channel 02 opens Xbox Remote Play. Search and settings fields keep normal text entry.

DIAL CHANNELS · 03–16
Select a future YouTube or IPTV programme to view its title, airtime and description when available. Scroll with Up or Down and close with B or Escape. Selecting a Dial channel or its current programme tunes to what is on now. Restart plays the current programme from the beginning. Go live returns to the scheduled position.
Open Settings → Dial Channels to turn individual channels on or off. Hide channel in the guide turns the same switch off. All fourteen are on by default. Switching one off leaves the other numbers unchanged. Each channel loops eligible uploads from the past seven days, newest first, and skips hidden creators. Themed channels use the individual video's YouTube category. Subscription category overrides only affect browsing.

05  Dial Blogs     People & Blogs
06  Dial Gaming    Gaming
07  Dial Film      Film & TV
08  Dial Auto      Autos
09  Dial Tech      Technology
10  Dial H&S       How-to & Style
11  Dial Music     Music
12  Dial Sports    Sports
13  Dial Docs      Education
14  Dial Entertainment   Entertainment
15  Dial Travel    Travel
16  Dial Pets      Pets & Animals

Dial Recents · CHANNEL 03
Watch a continuous loop of the past seven days of videos in your subscription guide, ordered newest first. Hidden creators and live streams are excluded. Older saved guides need YouTube access to fill in missing release dates.

Dial News · CHANNEL 04
Recent videos from visible subscriptions in YouTube’s News & Politics category or tagged “news” appear here and under News. The schedule loops through the last seven days of uploads in descending publication order. Older guides acquire explicit tags on the next sync.

STINGRAY MUSIC · 3000 ONWARDS
Use All Channels or Music, search for Stingray, or type a four-digit channel number. Press A to play, then A again for fullscreen. Pause and Go live use the native HLS player. Live streams have no scheduled end or restart. Availability depends on the provider and region.
While enabled, Dial checks the playlist at launch, when switched on and every hour. Offline, it uses the last valid lineup or the bundled directory. Only selecting a station starts its stream.
https://raw.githubusercontent.com/iptv-org/iptv/refs/heads/master/streams/ca_stingray.m3u
Settings → Stingray Music turns the entire station group on or off. Dial remembers the switch and preserves individually hidden stations.
Settings → Twitch controls live Twitch channels without signing out. Use Manage Twitch for account settings and filters.

0.9.38 • Startup and Keychain
Quit older copies before opening this version. On first use, Dial combines the Google desktop client, YouTube read-only refresh token and Twitch session in one local Keychain item. Existing items can still require individual approval during the transition. Each original is retired after its replacement is verified. Older builds cannot read the new format. Subscription management remains separate. No password is stored by Dial.

For repeat local builds, provide the same valid signing identity with DIAL_SIGN_IDENTITY when running bash build.sh. The default is ad hoc, so changed builds may still require Keychain approval. Use security find-identity -v -p codesigning to list available signing identities.

IPTV-ORG
Open Settings → IPTV-ORG to search by country, provider or filename. Switch playlists on individually. All are off initially. Stingray Music has its own existing switch. Settings are saved locally. To remove a playlist, switch it off.
Channels start at 4000 in subscription order. The IPTV guide tab appears when channels are available. Only HTTPS HLS streams are included. Some streams may be offline or geographically restricted. Select the station or its current programme to tune in. Select a future listing for its scheduled time and any description supplied by the provider.
Dial refreshes enabled playlists hourly. Settings → IPTV-ORG shows progress for channels with matching provider IDs. Update guide requests new listings immediately. Dial uses the IPTV-ORG provider adapters and epg-grabber to request up to seven days and fills gaps from community XMLTV feeds. Some providers offer shorter schedules. Schedule unavailable means there is no matching programme for that time.
Dial saves app preferences in ~/Library/Preferences/ca.geekcafe.dial.plist. Earlier preferences are not imported.
Dial stores playlists and schedules locally in ~/Library/Application Support/ca.dforward.dial/EPG. Cached listings are refreshed every four hours while Dial runs. Direct requests reveal the requested channel and date and your IP address to the provider. Switching off a playlist stops new requests for channels exclusive to it.
https://github.com/iptv-org/iptv/tree/master/streams
https://github.com/iptv-org/epg/blob/master/GUIDES.md

Starting in 0.9.45, tune an IPTV-ORG station once to remember it. Dial opens its live stream on the next launch, even if its channel number changes. Hidden or removed stations are skipped. Choosing another channel during startup cancels pending resume.
Pluto TV playlists use native channel IDs to match regional XMLTV listings, including stations without a tvg-id. Regional listings are refreshed hourly. Their time window varies by region and can be shorter than seven days.

Settings → IPTV-ORG → Auto-hide unavailable streams is off by default. When enabled, Dial checks HLS playlists in the background at startup, when adding a playlist, and on hourly or manual refresh. This contacts stream providers without playing media. Automatically hidden stations return after a successful check. Inconclusive checks leave visibility unchanged. Dial also checks playback when you tune a station. If no feed starts within 20 seconds per attempt, the station moves to Hidden Channels. Restore one there or turn the switch off to restore all automatically hidden stations. Manually hidden stations stay hidden. Missing programme listings alone never hide a station.
Programme listings appear in the open guide as downloads arrive. You can leave Settings while the update runs.

IPTV channels appear under IPTV and their matching guide categories. Dial uses a bundled IPTV-ORG category index, station names and programme tags as schedules arrive. A station may appear in several categories. Settings → Colour categories hides or shows the colour cues without changing filters.
Dial checks for new releases at launch and hourly while running. Use the D-pad to select, A to confirm, or B to postpone. Choose Install & Restart to download, install and relaunch, or Remind Me Later to postpone.
