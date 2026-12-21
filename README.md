# WindowDismiss

[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](#license)

![Animated demo showing X closing one document and Q quitting the editor while Calculator stays open](windowdismiss.gif)

*Animated example · Three documents in one editor and a separate calculator.*

Close a window or quit an app directly from Mission Control on Apple silicon Macs running macOS 15 or later. [Check compatibility](#compatibility).

**[Download v0.9.1 for Apple silicon](https://github.com/egepmr/WindowDismiss/releases/download/v0.9.1/WindowDismiss-0.9.1-arm64.dmg)** · [Build from source](#build-and-run) · [First launch](#first-launch) · [Privacy](#privacy-and-permissions)

| In Mission Control | Button | Hover and press | Optional mouse shortcut |
| --- | --- | --- | --- |
| Close one window | Red × | **W** | Middle click |
| Quit the app and close all its windows | Blue Q | **Q** | ⌘ + middle click |

Quitting sends a normal quit request. Apps can prompt you to save or cancel. Finder is excluded from quitting.

## New in v0.9.1

- **Chrome window closing.** Use **W**, the red **×** or middle click to close a normal or Incognito window in Mission Control. **Q** still quits the app.
- **Same title, different windows.** WindowDismiss now uses window IDs when available, so it can distinguish two windows showing the same page even when their titles match.
- **Localized browser titles.** When window IDs are unavailable, WindowDismiss recognizes common browser suffixes and localized Chrome Incognito labels. It skips ambiguous matches.

**Updating from v0.9.0?** Choose **Check for Updates… → Download & Quit**, drag WindowDismiss to Applications and choose **Replace**. For v0.8.1 and earlier, [download and install the DMG manually](#install-from-the-dmg).

## Compatibility

The DMG targets **macOS 15 and later on Apple silicon**. Intel Macs are unsupported.

| macOS | Test status |
| --- | --- |
| 27 | Automated tests passed on 27.3 |
| 26 Tahoe | Untested |
| 15 Sequoia | Untested |

Mission Control and Accessibility behavior may vary between macOS versions. If something fails, [open a GitHub issue](https://github.com/egepmr/WindowDismiss/issues/new) with your macOS version, Mac model and steps to reproduce the problem.

## Shortcuts and updates

- **W replaces X** for closing a window. Hover over the thumbnail and press **W** or **Q** without Command. The red × button still closes a single window.
- **Check for Updates…** shows the installed version next to the menu item. Click to compare it with the latest public GitHub release. When a newer version is available, choose **Download & Quit**, **View on GitHub** or **Later**. If the DMG or its checksum is missing, use **View on GitHub**.
- **Repair Accessibility Access…** helps when an old permission entry stops working. [Restore access after an update](#restore-access-after-an-update).

## Menu bar controls

Open the WindowDismiss menu bar icon to customize these settings. Your choices persist across launches.

- **Button Visibility** — Choose **Always Visible** (default), **Show on Hover** to see controls only on the thumbnail under the pointer, or **Never Show** to use just the enabled shortcuts.
- **Button Size** — Choose **Small**, **Medium** (default) or **Large**. On narrow thumbnails, the quit button may be hidden to keep the controls inside the window.
- **Middle Click to Close** — Press and release the mouse wheel over a thumbnail to close that window while staying in Mission Control.
- **⌘ + Middle Click to Quit** — Hold Command and middle-click a thumbnail to quit its app while staying in Mission Control.

Both mouse shortcuts are off by default. Enable either one independently. For a minimal setup, select **Never Show** and enable both mouse shortcuts. The W and Q keys have their own switch.

## 🌐 Supported Languages

- 🇬🇧 English
- 🇩🇪 Deutsch
- 🇹🇷 Türkçe

WindowDismiss automatically uses your primary system language if supported. Otherwise, it defaults to English.

To change languages, open **Language** in the WindowDismiss menu bar menu. Choose **System Default** to follow your Mac’s language again.

## Install from the DMG

WindowDismiss 0.9.1 is signed locally (ad hoc). It has no Apple Developer ID signature or Apple notarization. macOS may block the first launch because it cannot verify the developer or check the app for malicious software.

1. Download the DMG from the [official v0.9.1 release](https://github.com/egepmr/WindowDismiss/releases/tag/v0.9.1).
2. Check the download using the command below. If the check fails, stop and discard the file.
3. If an older copy is running, quit it from the menu bar. Open the DMG.
4. Drag **WindowDismiss** onto **Applications**. If Finder asks, choose **Replace**. **Keep Both** leaves two copies installed.
5. Eject the disk image and launch **WindowDismiss** from Applications.

**Using Download & Quit?** WindowDismiss downloads the DMG to Downloads, checks its size and SHA-256 against GitHub’s release metadata, opens it and quits. Continue at step 4. If you cancel the download or verification fails, the app stays open.

**Updating?** If the buttons disappear or shortcuts stop working, [restore access after an update](#restore-access-after-an-update).

<details>
<summary>Verify the v0.9.1 download in Terminal</summary>

If you saved the file in Downloads, run this command. Expect `WindowDismiss-0.9.1-arm64.dmg: OK`.

```sh
cd ~/Downloads && echo '998a8bbedc536f39bb84ad7e48c84d50e3b04ca0977f52ddc37743148fed9341  WindowDismiss-0.9.1-arm64.dmg' | shasum -a 256 -c -
```

A match confirms the file matches the release checksum. It cannot establish that the software is safe.

</details>

## First launch

If the app opens normally, skip to [Privacy and permissions](#privacy-and-permissions).

> [!WARNING]
> If macOS says the app is damaged, contains malware or will damage your computer, stop. Do not override that warning.

For an **unverified developer** or **Apple cannot check for malicious software** alert, proceed only if you trust the source and have verified the download. You can also [inspect and build the code yourself](#build-and-run).

1. Dismiss the verification alert. Open **System Settings → Privacy & Security**.
2. Scroll down to **Security** and check that the blocked app is **WindowDismiss**.
3. If **Open Anyway** is available, select it. Review the confirmation and choose **Open** only if you want to allow this app.

<img src="https://cdsassets.apple.com/live/7WUAS350/images/macos/sequoia/macos-sequoia-system-settings-privacy-and-security-open-app-anyway.png" alt="Apple screenshot of Privacy and Security with Open Anyway highlighted" width="600">

*Screenshot courtesy of [Apple Support](https://support.apple.com/en-us/102445). Apple shows “Example App” on macOS Sequoia. Look for WindowDismiss on your Mac. The layout may differ on macOS 27.*

This creates an exception for the app. Leave system-wide protections enabled.

## Build and run

Build on an Apple silicon Mac with Xcode or the Xcode Command Line Tools. The build script reads the deployment target from `LSMinimumSystemVersion` in `Info.plist`. The build uses Apple tools and frameworks only. If needed, run `xcode-select --install` first.

1. [Download the v0.9.1 source ZIP](https://github.com/egepmr/WindowDismiss/archive/refs/tags/v0.9.1.zip) and extract it. Review [main.swift](https://github.com/egepmr/WindowDismiss/blob/v0.9.1/main.swift) and [build.command](https://github.com/egepmr/WindowDismiss/blob/v0.9.1/build.command) before running them.
2. In Finder, right-click the extracted folder and choose **Services → New Terminal at Folder**. Alternatively, type `cd ` with a trailing space in Terminal, drag the folder into Terminal and press Return.
3. Run this line to build the app and reveal it in Finder.

```sh
zsh build.command && open -R build/WindowDismiss.app
```

Drag the selected app into **Applications** and open it. Rebuilding can change the local signature, so macOS may ask you to grant access again.

## Privacy and permissions

**Window management works offline.** **Check for Updates…** shows the installed version and contacts GitHub only when clicked. The request retrieves the latest public release without sending window titles or preferences. GitHub receives standard connection information such as your IP address. Choosing **Download & Quit** requests the DMG from GitHub. Checks and downloads require your action. Installation is always manual.

The app sends no analytics and captures no screenshots. It handles window IDs, positions and, when needed, titles in memory. Language, display and shortcut preferences are saved locally.

Accessibility is a broad permission. WindowDismiss uses it to find Mission Control thumbnails, match them to windows of the same app by window ID or, when unavailable, by title, and press the selected window’s close button. The Q action asks the matching app to quit. You can inspect these operations in [main.swift](main.swift).

When either mouse shortcut is enabled and eligible Mission Control thumbnails are present, WindowDismiss uses a mouse event tap. It intercepts matching middle clicks so they do not dismiss Mission Control. Other mouse buttons pass through.

1. If you trust the app, click its menu bar icon and choose **Open Accessibility Settings…**. Enable **WindowDismiss** in the panel that opens. The panel name varies across macOS versions.
2. Open Mission Control with **Control–Up Arrow** or a trackpad gesture. Try **W** on a disposable window first.
3. To revoke access, return to the same settings panel and disable or remove WindowDismiss.

## Restore access after an update

macOS may still list WindowDismiss in System Settings while denying access to the updated app. Locally signed builds can have a different signature after each update.

1. Quit any older copy. Eject the DMG and open **WindowDismiss** from **Applications**. If the menu bar icon is hidden, open the app again.
2. Click the menu bar icon. If it says **Accessibility access required**, choose **Repair Accessibility Access…**. This option only appears when macOS reports missing access.
3. Choose **Reset and Open Settings**. This clears only WindowDismiss’s Accessibility entry. You still decide whether to grant access.
4. **No permission prompt?** On macOS 27.3 a separate prompt may never appear. WindowDismiss opens System Settings if access is still missing. You can also open **System Settings → Privacy & Security → System & App Protection Override** manually. On earlier versions look for **Accessibility**.
5. Click **+** and select **WindowDismiss** under **Recently Requested**, or choose the installed copy from **Applications**. Review the requested access and approve only if you trust the app.
6. Confirm the menu says **WindowDismiss is active**. Open Mission Control and try the red × on a disposable window.

**Still stuck?** If a stale entry remains, select only WindowDismiss in that panel, remove it with **−**, then use **+** to add the installed copy again. Reopen WindowDismiss if it closed. If the menu already says the app is active, check that it is not paused, **Button Visibility** is set to **Always Visible**, and the W/Q shortcuts are enabled.

Local builds use ad hoc signing by default. To reuse an existing signing identity across builds, run `WINDOWDISMISS_SIGN_IDENTITY="Your signing identity" zsh build.command`. Changing signing identities can require fresh approval.

## Preferences and limitations

- Pause WindowDismiss, disable W and Q, or enable **Open at Login** from the menu bar. Reopen the app to restore a hidden icon.
- When shortcuts are enabled, the app registers the physical W and Q keys while it detects eligible thumbnails. Key positions may differ by keyboard layout.
- Tested on macOS 27.3 with Apple silicon. WindowDismiss checks the current desktop on each display using a read-only, undocumented SkyLight interface. If the active desktop cannot be identified, the app hides its controls.
- Window matching depends on the Mission Control accessibility hierarchy. The thumbnail’s `wid` attribute and the `_AXUIElementGetWindow` function are undocumented and may vary across macOS versions. When available, window IDs distinguish even identically titled windows. An ID mismatch cancels the close request. Without ID support, WindowDismiss requires a unique title match and recognizes common browser title suffixes. Missing or ambiguous titles can prevent matching in this mode. Some apps may reject close or quit requests.

To uninstall, turn off **Open at Login**, revoke access, quit WindowDismiss and move it to the Trash.

## Development

Run `xcrun swift -D TEST main.swift` to test version comparisons, update verification, permission reset scope, language selection, login item states, window matching, pointer targeting, key repeat handling, button visibility, sizing and middle-click actions. To regenerate the icon, run `zsh icon.command` before building.

To package the DMG, install `dmgbuild==1.6.5` in a Python virtual environment, activate it and run `zsh package.command`. The script builds a fresh app, embeds the license and source archive, and verifies the image and app signature before writing to `releases/`. Packaging tools are not required to run WindowDismiss.

## License

Copyright © 2026 egepmr.

Starting with **v0.7.1**, WindowDismiss is licensed under the [GNU General Public License](LICENSE), version 3 or, at your option, any later version (**GPL-3.0-or-later**). See the [license notice](NOTICE.txt) and [corresponding source for v0.9.1](https://github.com/egepmr/WindowDismiss/tree/v0.9.1).

Releases through **v0.7.0** remain available under their original [MIT license](https://github.com/egepmr/WindowDismiss/blob/v0.7.0/LICENSE). This change does not alter the terms of those releases.
