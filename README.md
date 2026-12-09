# Doon

A calm, lightweight planner built around your day: to-dos, countdowns and habits in one small app.

## What it does

- **Today**: everything due today in one place. Unfinished to-dos roll over to the next day if you want them to.
- **To-dos**: type naturally, like "call mom tomorrow 6pm every week", and Doon fills in the date, time and repeat for you. Lists, folders, notes, reminders and undo.
- **Soon**: countdowns to the dates that matter, with alerts before they arrive.
- **Habits**: daily check-ins with streaks.
- **Widgets** on the Android home screen for today's to-dos, countdowns and habits.

## Private by design

- Works fully offline. Without an account, nothing ever leaves your device.
- No analytics, ads, crash reporting or tracking.
- Sync is optional. When you sign in, everything is encrypted on your device (AES-256-GCM, with a key derived from your password) before upload, so the server only stores data it cannot read.
- Your password is the only way to unlock synced data. If you forget it, nobody, including the developer, can recover that data.
- Accounts unused for six months are deleted automatically.

## Download

Get the latest version from [Releases](../../releases/latest).

| Platform | Built with | Status |
| --- | --- | --- |
| Android | Kotlin, Jetpack Compose | Available (`.apk`) |
| macOS | Swift, SwiftUI | Available (`.dmg`) |
| Windows | Kotlin, Compose Desktop | Beta (`.exe`) |
| iPhone | Swift, SwiftUI | Coming soon on TestFlight |

On Windows, SmartScreen may warn because the installer is not code-signed yet. On macOS, right-click the app and choose Open the first time.

## How it is built

```
kotlin/     Android and Windows apps (one Gradle build)
swift/      macOS and iPhone apps (one Swift package)
assets/     fonts and icons shared by every app
contract/   expected results the Kotlin and Swift tests both check, so the apps stay compatible
releases/   where finished builds are written
```

| Build | Command | Output |
| --- | --- | --- |
| Android | `cd kotlin && ./gradlew :android:release` | `releases/android/` |
| Windows | `cd kotlin && ./gradlew :windows:release` (on Windows, needs WiX Toolset 3) | `releases/windows/` |
| macOS | `swift/scripts/build-mac.sh` | `releases/macos/` |
| iPhone | open `swift/iPhone/Doon.xcodeproj` in Xcode 16+, or `swift/scripts/build-iphone.sh` | `releases/iphone/` |

Kotlin builds need JDK 21 and the Android SDK.

## Contributing

Ideas, bug reports and improvements are welcome. Before you start on code, email **madebykunal@gmail.com** with what you would like to change. Once we agree on it, fork the repository and open a pull request.

Bug reports and feature ideas can go straight into [Issues](../../issues).

## License

Doon is **source-available, not open source**. You may read the code and use the official builds, but you may not copy it, redistribute it or use it to build your own app. See [LICENSE](LICENSE) for the full terms. Fonts are under the SIL Open Font License (see `licenses/`).
