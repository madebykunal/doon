# Doon

Day-based to-dos, countdowns and habits, for Android, Windows and Mac.

Works fully offline. An optional account (email and password) syncs your devices; everything is encrypted on the device with a key made from your password before it is uploaded, so the server only stores unreadable data.

## Platforms

| Platform | Language        | Folder              | Status                              |
| -------- | --------------- | ------------------- | ----------------------------------- |
| Android  | Kotlin, Compose | `kotlin/androidApp` | Released, with home-screen widgets  |
| Windows  | Kotlin, Compose | `kotlin/windowsApp` | Beta (`.exe` installer)             |
| macOS    | Swift, SwiftUI  | `apple/`            | Released (`.dmg`)                   |
| iPhone   | Swift, SwiftUI  | `apple/`            | Planned                             |

## Project layout

```
apple/                   Swift apps for Mac and iPhone (one Swift package)
  Sources/DoonCore/      logic, database and sync shared by both
  Sources/DoonMac/       the Mac app
  Tests/                 unit tests for DoonCore
kotlin/                  Kotlin apps for Android and Windows (one Gradle build)
  shared/                logic, data, state and Compose screens used by both
  androidApp/            Android: start-up, database, reminders, widgets, settings
  windowsApp/            Windows desktop app (can still build the older Kotlin Mac app)
assets/                  fonts and app icons used by every app
contract/                expected outputs of the shared logic; both the Kotlin and Swift tests must reproduce them
licenses/                font licences
version.properties       one version number for every app
```

Each language keeps its own code; the apps stay compatible through the same database layout and the same encrypted sync format. `contract/compat.tsv` is written by the Kotlin tests (`DOON_WRITE_CONTRACT=1`) and checked by both, so the two codebases can't drift apart.

## Build

Kotlin needs JDK 21, and the Android build needs the Android SDK (set `sdk.dir` in `kotlin/local.properties`). Run these from `kotlin/`:

```bash
./gradlew :androidApp:testDebugUnitTest :androidApp:lintDebug   # tests and lint
./gradlew :androidApp:assembleRelease   # androidApp/build/outputs/apk/release/doon-v<version>.apk
./gradlew :windowsApp:windowsRelease    # windowsApp/build/release/Doon-<version>.exe (on Windows, needs WiX Toolset 3)
```

The Windows installer is built by the **Windows app** GitHub Actions workflow (run it by hand, or push a `v*` tag). Android release signing reads an optional, git-ignored `kotlin/keystore.properties`; without it, release builds use the debug key.

The Mac app is built from `apple/` with only the Command Line Tools: `apple/scripts/build-mac.sh` writes `apple/build/Doon-<version>.dmg`. See `apple/README.md`.

## Privacy

Without an account nothing leaves the device. There is no analytics, crash reporting, ads or tracking.

## Licence

MIT, see `LICENSE`. Fonts are under the SIL Open Font License, see `licenses/`.
