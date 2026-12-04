# DeviceTray

DeviceTray is a macOS menu-bar app for mobile developers who test on iOS Simulators and Android emulators. It puts the commands you'd otherwise type into `xcrun simctl` and `adb` behind one panel: open a deep link, send a test push notification, set a location, change the status bar, take a screenshot or record the screen.

It runs locally, has no account or server, and only talks to the simulator and emulator tools already on your Mac.

## Who it's for

iOS and Android developers and testers who switch between simulators and emulators many times a day and are tired of looking up `simctl` and `adb` flags.

## Status

Early development. The menu-bar panel lists your iOS Simulators from `xcrun simctl list devices --json`, grouped by runtime with booted ones first and a green dot on each booted one. A refresh button reloads the list. Each row has a Boot or Shut Down button, and Simulator.app opens after a boot. On a booted simulator, the link button opens a field where you can enter a deep link or universal link, which DeviceTray opens with `xcrun simctl openurl`. The bell button sends a push notification with `xcrun simctl push`. Choose a JSON payload file and enter the app's bundle ID, or leave the bundle ID empty if the payload has a `Simulator Target Bundle` key. DeviceTray checks that the payload is a JSON object of 4096 bytes or less with an `aps` dictionary, and remembers the last file and bundle ID. The location button opens latitude and longitude fields with Set and Clear buttons, which run `xcrun simctl location set` and `xcrun simctl location clear`. DeviceTray checks that latitude is from -90 to 90 and longitude from -180 to 180, and remembers the last values. The camera button opens a menu with Copy to Clipboard, Save to a folder and Choose Folder. Both take a PNG with `xcrun simctl io screenshot`. Copy puts the image on the clipboard and deletes the temporary file. Save writes `DeviceTray 2026-12-02 at 14.05.33.png` to the chosen folder, which is the Desktop until you pick another and is remembered after that. The battery button opens Clean status bar and Clear buttons. Clean status bar runs `xcrun simctl status_bar override` with the time set to 9:41, the battery charged at 100, four cellular bars, three Wi-Fi bars and Wi-Fi as the data network. Clear runs `xcrun simctl status_bar clear`. The rest is planned in [ROADMAP.md](ROADMAP.md).

## Built with

- Swift and SwiftUI (`MenuBarExtra`), macOS 14 or later
- `xcrun simctl` for iOS Simulators and `adb` for Android emulators
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) to generate the Xcode project from `project.yml`

## Running it

You need Xcode 16 or later and XcodeGen (`brew install xcodegen`). Android features also need the Android SDK platform tools (`adb`).

```sh
git clone https://github.com/emmanuelkehinde/DeviceTray.git
cd DeviceTray
xcodegen generate
open DeviceTray.xcodeproj
```

Run the `DeviceTray` scheme. The app has no Dock icon, and it appears in the menu bar as a phone symbol.

Run the tests with:

```sh
xcodebuild -project DeviceTray.xcodeproj -scheme DeviceTray -destination 'platform=macOS' test
```

## License

MIT. See [LICENSE](LICENSE).
