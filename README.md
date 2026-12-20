# WindowDismiss

Close a window or quit its app without leaving Mission Control. WindowDismiss is a small Swift menu bar utility for macOS 27.

| In Mission Control | Click | Or hover and press |
| --- | --- | --- |
| Close one window | Red × | **X** |
| Quit the app, including its other windows | Blue Q | **Q** |

Quitting sends a normal quit request. Apps can prompt you to save or cancel. Finder is excluded from quitting.

## Build and run

Use macOS 27 and Xcode or the Xcode Command Line Tools. The build uses Apple frameworks and tools only.

1. Download the source ZIP from **Code** and extract it, or clone this repository.
2. In Terminal, open the project directory and run `zsh build.command`.
3. Drag `build/WindowDismiss.app` into Applications and open it.
4. Click the menu bar icon and choose **Open Accessibility Settings…**. Grant access to WindowDismiss only after reviewing the code and deciding you trust it.
5. Open Mission Control with Control–Up Arrow or a trackpad gesture. Try closing a disposable window first.

The build is locally signed. After rebuilding, macOS may ask you to grant access again. To regenerate the included icon, run `zsh icon.command` before building.

## Preferences

Use the menu bar to pause the app, turn X and Q on or off, or launch at login. If you hide the icon, reopen WindowDismiss from Applications to restore it.

**Language** follows your primary system language on launch. English, Deutsch and Türkçe are supported. Other languages default to English. Choose a language manually or return to **System Default** at any time.

## Privacy and limitations

Accessibility is a powerful permission. WindowDismiss uses it to read window titles and geometry and to press a window’s close button. It processes this information in memory, with no network calls, analytics or screen capture. The app registers the physical X and Q keys while it detects eligible thumbnails and shortcuts are enabled. Key positions may differ on other keyboard layouts.

Window matching depends on the macOS 27 Mission Control accessibility hierarchy. Missing or duplicate titles can prevent matching. Some apps may reject a close or quit request. Only macOS 27.3 on Apple silicon has been used for development.

To remove the app, turn off **Open at Login**, quit WindowDismiss, revoke its access in System Settings and move it to the Trash.

## Tests

Run `xcrun swift -D TEST main.swift` for language selection, login item states, window matching, pointer targeting and key repeat tests.

## License

[MIT](LICENSE)
