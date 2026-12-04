# Doon

Day-based to-dos, countdowns and habits. Kotlin and Compose.

Works fully offline. An optional account (email and password) syncs your devices; everything is encrypted on the device with a key made from your password before it is uploaded, so the server only stores unreadable data.

## Platforms

| Platform | Folder        | Status                              |
| -------- | ------------- | ----------------------------------- |
| Android  | `androidApp/` | Released, with home-screen widgets  |
| macOS    | `desktopApp/` | Released                            |
| Windows  | `desktopApp/` | Beta (same desktop app, `.exe`)     |
| iOS      | `iosApp/`     | Planned                             |

## Project layout

```
shared/                  code used by every app
  src/main/kotlin/com/madebykunal/doon/
    lib/                 pure logic: dates, smart input, repeat rules, countdown and habit maths, markdown, encryption
    data/                models and repositories (all SQL lives here), sync queue
    state/               settings, navigation, editor, dialogs, to-do actions, account and sync
    ui/                  Compose screens and components: today, to-dos, lists, countdowns, habits, sheets, account, theme
  src/main/res/font/     app fonts (Latin subsets)
  src/test/              unit tests for lib/

androidApp/              Android app: start-up, database helper, reminders, widgets, settings, onboarding
desktopApp/              desktop app (macOS, later Windows): window, sidebar, settings, JDBC database, reminders,
                         and small stand-ins for the few Android classes the shared code uses
licenses/                font licences
```

Both apps compile `shared/` as part of their own sources. Platform-specific code stays in its app folder.

## Build

Requires JDK 21. The Android build also needs the Android SDK (set `sdk.dir` in `local.properties`).

```bash
./gradlew :androidApp:testDebugUnitTest :androidApp:lintDebug   # tests and lint
./gradlew :desktopApp:compileKotlin                             # check the shared code on desktop
./gradlew :androidApp:assembleRelease   # androidApp/build/outputs/apk/release/doon-v<version>.apk
./gradlew :desktopApp:macRelease        # desktopApp/build/release/Doon-<version>.dmg (on a Mac, needs jpackage)
./gradlew :desktopApp:windowsRelease    # desktopApp/build/release/Doon-<version>.exe (on Windows, needs WiX Toolset 3)
```

The version for every platform is set once in `gradle.properties`. Installers can only be built on their own OS; the Windows installer is built by the **Windows app** GitHub Actions workflow (run it by hand, or push a `v*` tag).

Release signing for Android reads an optional, git-ignored `keystore.properties`; without it, release builds use the debug key.

## Privacy

Without an account nothing leaves the device. There is no analytics, crash reporting, ads or tracking.

## Licence

MIT, see `LICENSE`. Fonts are under the SIL Open Font License, see `licenses/`.
