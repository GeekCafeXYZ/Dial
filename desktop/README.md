# Dial 2 desktop beta

Both platforms use the guide, main process, preload, playback, controller and account code in this directory. Make shared changes here. The Swift app remains available independently in Source. Its existing icon, playback helpers, station list and EPG worker are also used by the desktop build.

## First run and data transfer

- On Apple Silicon, extract the Mac ZIP into a separate folder so you can keep both copies of Dial.app. The preview is ad hoc signed and has no Apple notarization.
- On Windows x64, extract the entire ZIP and run Dial.exe. The preview is unsigned and reuses the previous Windows preview profile.
- To transfer between computers choose Settings → Back up, then Settings → Restore on the destination. Backups can contain private subscription names, hidden channels and adult channel preferences. Keep them private. You can also restore an old Mac guide plist or a Windows preview JSON array.
- Sign in separately on each computer. Backups omit credentials, cookies and provider sessions. IPTV schedules, live status and stream URLs refresh independently. For YouTube choose Set up Google and select your own Google Cloud Desktop client JSON once. Then choose Sign in with Google.

Use Command on macOS or Ctrl on Windows with comma for Settings, G to return to the guide, Shift+B to back up and Shift+R to restore. F11 toggles fullscreen.

## Build and test

Use Node 22.24.0, npm and Git. From desktop run the following on either platform.

    npm ci --ignore-scripts --no-fund --no-audit
    npm run prepareApp
    npm test

On macOS build the preview and exercise its interface using an isolated profile.

    npm run dist -- --preview
    bash test-package.sh

Build the portable Windows preview on either platform. Run the PowerShell 7 package tests on Windows.

    npm run build
    ./test-package.ps1

Artifacts go in ../.build/desktop. A clean build fetches the pinned EPG source and IPTV categories. A local native build can provide the compiled EPG and categories. The UI tests use a simulated OAuth server response. Before release, check live logins, provider playback, a physical controller and actual signed updates on both systems.

## Releases

The desktop workflow builds previews and runs tests on pushes to main, matching pull requests and manual runs. A matching v2.* version tag additionally builds signed Mac ZIP and DMG files and the Windows NSIS installer after both preview jobs pass. Configure the desktop-release GitHub environment with MAC_CERT, MAC_CERT_PASSWORD, APPLE_ID, APPLE_APP_SPECIFIC_PASSWORD, APPLE_TEAM_ID, WIN_CERT and WIN_CERT_PASSWORD. Use Developer ID Application and Windows code signing certificates.

Review signed artifacts before publishing. Attach both platforms' signed files, blockmaps and updater YAML files to the matching GeekCafeXYZ/Dial release. The workflow never publishes automatically. Previews open GitHub Releases for manual downloads. Installer builds use electron-updater and ask before downloading and restarting. The Swift Sparkle feed is independent.
