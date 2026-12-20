# WindowDismiss

[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](#license)

![Animated demo showing X closing one document and Q quitting the editor while Calculator stays open](windowdismiss.gif)

*Animated example · Three documents in one editor and a separate calculator.*

Close a window or quit an app directly from Mission Control on macOS 27.

**[Download v0.7.1 for Apple silicon](https://github.com/egepmr/WindowDismiss/releases/download/v0.7.1/WindowDismiss-0.7.1-arm64.dmg)** · [Build from source](#build-and-run) · [First launch](#first-launch) · [Privacy](#privacy-and-permissions)

| In Mission Control | Button | Hover and press | Optional mouse shortcut |
| --- | --- | --- | --- |
| Close one window | Red × | **X** | Middle click |
| Quit the app and close all its windows | Blue Q | **Q** | ⌘ + middle click |

Quitting sends a normal quit request. Apps can prompt you to save or cancel. Finder is excluded from quitting.

## Menu bar controls

Open the WindowDismiss menu bar icon to customize these settings. Your choices persist across launches.

- **Button Visibility** — Choose **Always Visible** (default), **Show on Hover** to see controls only on the thumbnail under the pointer, or **Never Show** to use just the enabled shortcuts.
- **Button Size** — Choose **Small**, **Medium** (default) or **Large**. On narrow thumbnails, the quit button may be hidden to keep the controls inside the window.
- **Middle Click to Close** — Press and release the mouse wheel over a thumbnail to close that window while staying in Mission Control.
- **⌘ + Middle Click to Quit** — Hold Command and middle-click a thumbnail to quit its app while staying in Mission Control.

Both mouse shortcuts are off by default. Enable either one independently. For a minimal setup, select **Never Show** and enable both mouse shortcuts. The X and Q keys have their own switch.

## Install from the DMG

WindowDismiss 0.7.1 is signed locally (ad hoc). It has no Apple Developer ID signature or Apple notarization. macOS may block the first launch because it cannot verify the developer or check the app for malicious software.

1. Download the DMG from the [official v0.7.1 release](https://github.com/egepmr/WindowDismiss/releases/tag/v0.7.1).
2. Check the download using the command below. If the check fails, stop and discard the file.
3. If updating, quit WindowDismiss first. Open the DMG, drag **WindowDismiss** into **Applications**, eject the disk image and open the app from Applications.

<details>
<summary>Verify the v0.7.1 download in Terminal</summary>

If you saved the file in Downloads, run this command. Expect `WindowDismiss-0.7.1-arm64.dmg: OK`.

```sh
cd ~/Downloads && echo '422aaa8d8ed6ca0f9f484687ac798649acba6d73009685470d55c9d89a9ea8b5  WindowDismiss-0.7.1-arm64.dmg' | shasum -a 256 -c -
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

Use macOS 27 with Xcode or the Xcode Command Line Tools. The build uses Apple tools and frameworks only. If needed, run `xcode-select --install` first.

1. [Download the v0.7.1 source ZIP](https://github.com/egepmr/WindowDismiss/archive/refs/tags/v0.7.1.zip) and extract it. Review [main.swift](https://github.com/egepmr/WindowDismiss/blob/v0.7.1/main.swift) and [build.command](https://github.com/egepmr/WindowDismiss/blob/v0.7.1/build.command) before running them.
2. In Finder, right-click the extracted folder and choose **Services → New Terminal at Folder**. Alternatively, type `cd ` with a trailing space in Terminal, drag the folder into Terminal and press Return.
3. Run this line to build the app and reveal it in Finder.

```sh
zsh build.command && open -R build/WindowDismiss.app
```

Drag the selected app into **Applications** and open it. Rebuilding can change the local signature, so macOS may ask you to grant access again.

## Privacy and permissions

**WindowDismiss works offline.** The app makes no network requests, sends no analytics and captures no screenshots. It handles window titles and positions in memory. Language, display and shortcut preferences are saved locally.

Accessibility is a broad permission. WindowDismiss uses it to find Mission Control thumbnails, match them to windows by app and title, and press the selected window’s close button. The Q action asks the matching app to quit. You can inspect these operations in [main.swift](main.swift).

When either mouse shortcut is enabled and eligible Mission Control thumbnails are present, WindowDismiss uses a mouse event tap. It intercepts matching middle clicks so they do not dismiss Mission Control. Other mouse buttons pass through.

1. If you trust the app, click its menu bar icon and choose **Open Accessibility Settings…**. Enable **WindowDismiss** in the panel that opens. The panel name varies across macOS versions.
2. Open Mission Control with **Control–Up Arrow** or a trackpad gesture. Try **X** on a disposable window first.
3. To revoke access, return to the same settings panel and disable or remove WindowDismiss.

## Preferences and limitations

- Pause WindowDismiss, disable X and Q, or enable **Open at Login** from the menu bar. Reopen the app to restore a hidden icon.
- **Language** follows your primary system language on launch. Choose English, Deutsch, Türkçe or **System Default**. Unsupported languages fall back to English.
- When shortcuts are enabled, the app registers the physical X and Q keys while it detects eligible thumbnails. Key positions may differ by keyboard layout.
- Tested on macOS 27.3 with Apple silicon. WindowDismiss checks the current desktop on each display using a read-only, undocumented SkyLight interface. If the active desktop cannot be identified, the app hides its controls. Window matching depends on the Mission Control accessibility hierarchy. Missing or duplicate titles can prevent matching. Some apps may reject close or quit requests.

To uninstall, turn off **Open at Login**, revoke access, quit WindowDismiss and move it to the Trash.

## Development

Run `xcrun swift -D TEST main.swift` to test language selection, login item states, window matching, pointer targeting, key repeat handling, button visibility, sizing and middle-click actions. To regenerate the icon, run `zsh icon.command` before building.

## License

Copyright © 2026 egepmr.

Starting with **v0.7.1**, WindowDismiss is licensed under the [GNU General Public License](LICENSE), version 3 or, at your option, any later version (**GPL-3.0-or-later**). See the [license notice](NOTICE.txt) and [corresponding source for v0.7.1](https://github.com/egepmr/WindowDismiss/tree/v0.7.1).

Releases through **v0.7.0** remain available under their original [MIT license](https://github.com/egepmr/WindowDismiss/blob/v0.7.0/LICENSE). This change does not alter the terms of those releases.
