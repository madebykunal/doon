# Doon for Mac and iPhone

One Swift package. `DoonCore` holds everything that isn't UI (logic, SQLite and sync) and is shared by the Mac and iPhone apps.

```
Sources/DoonCore/Lib/    dates, smart input, repeat rules, countdown and habit maths, markdown, colours, encryption, ordering keys
Sources/DoonCore/Data/   SQLite database and repositories
Sources/DoonCore/State/  settings, navigation, to-do actions with undo, account and sync
Sources/DoonMac/         the Mac app (SwiftUI): theme, components, screens, sheets, settings, reminders
Tests/DoonCoreTests/     unit tests, including the cross-platform contract
scripts/                 build and test scripts that work with only the Command Line Tools
```

## Build the Mac app

```bash
./scripts/build-mac.sh            # build/Doon.app and build/Doon-<version>.dmg
./scripts/build-mac.sh --no-dmg   # just the app
```

The script compiles with `swiftc` for Apple silicon and Intel, so the Command Line Tools are enough (no Xcode). The app is ad-hoc signed, so the first launch of a downloaded copy needs right-click › Open. It reads and writes the same files as the Kotlin Mac build in `~/Library/Application Support/Doon/`, so settings, data and the login carry over. Set `DOON_DATA_DIR` to run it against another folder.

Reminders and countdown alerts are scheduled with macOS notifications, so they arrive while Doon is closed. Doon asks for permission the first time something needs a notification.

## Test

```bash
./scripts/test.sh     # or: swift test
```

`ContractTests` reproduces `../contract/compat.tsv` line for line. That file is written by the Kotlin `ContractTest`, so the Swift and Kotlin apps parse to-dos, order items, count streaks and encrypt sync data identically.
