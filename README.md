# WindowDismiss

![Animated demo showing X closing one document and Q quitting the editor while Calculator stays open](windowdismiss.gif)

*Animated example · Three documents in one editor and a separate calculator.*

Close a window or quit an app directly from Mission Control on macOS 27.

**[Download v0.6.1 for Apple silicon](https://github.com/egepmr/WindowDismiss/releases/download/v0.6.1/WindowDismiss-0.6.1-arm64.dmg)** · [Build from source](#build-and-run) · [First launch](#first-launch) · [Privacy](#privacy-and-permissions)

| In Mission Control | Click | Or hover and press |
| --- | --- | --- |
| Close one window | Red × | **X** |
| Quit the app, including its other windows | Blue Q | **Q** |

Quitting sends a normal quit request. Apps can prompt you to save or cancel. Finder is excluded from quitting.

## Install from the DMG

WindowDismiss 0.6.1 is signed locally (ad hoc). It has no Apple Developer ID signature or Apple notarization. macOS may block the first launch because it cannot verify the developer or check the app for malicious software.

1. Download the DMG from the [official v0.6.1 release](https://github.com/egepmr/WindowDismiss/releases/tag/v0.6.1).
2. Check the download using the command below. If the check fails, stop and discard the file.
3. Open the DMG, drag **WindowDismiss** into **Applications**, eject the disk image and open the app from Applications.

<details>
<summary>Verify the v0.6.1 download in Terminal</summary>

If you saved the file in Downloads, run this command. Expect `WindowDismiss-0.6.1-arm64.dmg: OK`.

```sh
cd ~/Downloads && echo '6718127e255b3b48a103c60413ee99dc42b379544cc67a2f1b062858c6ad8c9f  WindowDismiss-0.6.1-arm64.dmg' | shasum -a 256 -c -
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

1. [Download the v0.6.1 source ZIP](https://github.com/egepmr/WindowDismiss/archive/refs/tags/v0.6.1.zip) and extract it. Review [main.swift](https://github.com/egepmr/WindowDismiss/blob/v0.6.1/main.swift) and [build.command](https://github.com/egepmr/WindowDismiss/blob/v0.6.1/build.command) before running them.
2. In Finder, right-click the extracted folder and choose **Services → New Terminal at Folder**. Alternatively, type `cd ` with a trailing space in Terminal, drag the folder into Terminal and press Return.
3. Run this line to build the app and reveal it in Finder.

```sh
zsh build.command && open -R build/WindowDismiss.app
```

Drag the selected app into **Applications** and open it. Rebuilding can change the local signature, so macOS may ask you to grant access again.

## Privacy and permissions

**WindowDismiss works offline.** The app makes no network requests, sends no analytics and captures no screenshots. It handles window titles and positions in memory. Language and shortcut preferences are saved locally.

Accessibility is a broad permission. WindowDismiss uses it to find Mission Control thumbnails, match them to windows by app and title, and press the selected window’s close button. The Q action asks the matching app to quit. You can inspect these operations in [main.swift](main.swift).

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

Run `xcrun swift -D TEST main.swift` to test language selection, login item states, window matching, pointer targeting and key repeat handling. To regenerate the icon, run `zsh icon.command` before building.

## License

[MIT](LICENSE)
