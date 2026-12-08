# Doon for Mac and iPhone

One Swift package. `DoonCore` holds everything that isn't UI (logic, SQLite and sync) and is shared by the Mac and iPhone apps.

```
Sources/DoonCore/Lib/    dates, smart input, repeat rules, countdown and habit maths, markdown, colours, encryption, ordering keys
Sources/DoonCore/Data/   SQLite database and repositories
Sources/DoonMac/         the Mac app (SwiftUI)
Tests/DoonCoreTests/     unit tests, including the cross-platform contract
scripts/                 build and test scripts that work with only the Command Line Tools
```

## Test

```bash
./scripts/test.sh     # or: swift test
```

`ContractTests` reproduces `../contract/compat.tsv` line for line. That file is written by the Kotlin `ContractTest`, so the Swift and Kotlin apps parse to-dos, order items, count streaks and encrypt sync data identically.
