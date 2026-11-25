# Doon

Day-based to-dos, countdowns and habits for Android (with home-screen widgets) and macOS. Kotlin and Compose.

Works fully offline. An optional account (email and password) syncs your devices; everything is encrypted on the device with a key made from your password before it is uploaded, so the server only stores unreadable data.

## Build

```bash
./gradlew :app:assembleRelease      # app/build/outputs/apk/release/doon-v<version>.apk
./gradlew :app:testDebugUnitTest :app:lintDebug
./gradlew :desktop:macRelease       # desktop/build/release/Doon-<version>.dmg (needs a full JDK 21 with jpackage)
```

The version for every platform is set once in `gradle.properties`.

## Project layout

```
app/src/main/java/com/madebykunal/doon/
  DoonApp.kt, MainActivity.kt   app start-up and the single activity
  data/      SQLite database, models and repositories (all SQL lives here), sync queue
  lib/       pure logic: dates, smart input, repeat rules, countdown and habit maths, markdown, encryption
  state/     settings, navigation, editor, dialogs, to-do actions, account and sync
  notify/    reminders, alarms and the full-screen alert
  widget/    home-screen widgets
  ui/        Compose screens: today, to-dos, lists, countdowns, habits, settings, sheets, account
app/src/test/       unit tests for lib/
desktop/            macOS app: compiles the shared code above plus desktop/src (window, settings, database)
licenses/           font licences
```
