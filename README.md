 <div align="center">
  <img src="assets/icons/doon-icon.png" alt="Doon logo" width="100" />

  <h1>Doon</h1>

  <p>A calm, lightweight planner built around your day.</p>

  <p>
    <a href="https://github.com/madebykunal/doon/releases/latest">
      <img src="https://img.shields.io/github/v/release/madebykunal/doon?display_name=tag" alt="Latest release" />
    </a>
  </p>

  <p>
    <a href="#download">Download</a> ·
    <a href="#features">Features</a> ·
    <a href="#privacy">Privacy</a> ·
    <a href="#building-from-source">Build from source</a>
  </p>
</div>

---

Doon brings your to-dos, countdowns and habits together in one small app. Plan your day, keep track of what matters and build routines without unnecessary complexity.

## Features

**Today**

Your day, in one place. See what's due, keep an eye on the week ahead and carry unfinished tasks over to the next day when needed.

**To-dos**

Create tasks naturally. Write something like `Call mom tomorrow 6pm every week`, and Doon works out the date, time and repetition.

You also get lists, folders, notes, reminders and undo.

**Soon**

Keep important dates close. Create countdowns for upcoming events and get alerts before they arrive.

**Habits**

Build routines with daily check-ins and streak tracking.

**Widgets**

Keep your tasks, countdowns and habits close with Android home-screen widgets.

## Screenshots

<p align="center">
  <img src="https://github.com/user-attachments/assets/74f6b17a-153c-4ca4-9880-dda84fb7bd57" width="160" height="347" />
  <img src="https://github.com/user-attachments/assets/82361574-af6f-4cd0-ac01-a78b9d3155bd" width="160" height="347" />
  <img src="https://github.com/user-attachments/assets/7980ecd9-c9fb-4d76-9cd2-6420eba4a2bf" width="160" height="347" />
  <img src="https://github.com/user-attachments/assets/ce912edb-c9a4-4db1-9ebb-852bc2262108" width="160" height="347" />
  <img src="https://github.com/user-attachments/assets/79a5964e-4002-47cd-9105-f60ac00a45cd" width="160" height="347" />
  <img src="https://github.com/user-attachments/assets/9017ccf4-bb0a-44c4-adb0-6053acc52d6c" width="160" height="347" />
</p>


<p align="center">
  <img src="https://github.com/user-attachments/assets/03070616-ae4a-4488-bba3-25bd3de2e780" width="420" height="263" />
  <img src="https://github.com/user-attachments/assets/ec957473-054a-4c7d-b3c1-72ab8d69d03c" width="420" height="263" />
</p>

<p align="center">
  <img src="https://github.com/user-attachments/assets/1002e243-90ac-435f-b3aa-72967620cd6f" width="420" height="263" />
  <img src="https://github.com/user-attachments/assets/b20c7610-1714-4244-bfbb-30524d33fc98" width="420" height="263" />
</p>

## Download

Get the latest version from [GitHub Releases](https://github.com/madebykunal/doon/releases/latest).

| Platform | Technology | Status |
| --- | --- | --- |
| Android | Kotlin, Jetpack Compose | Available · `.apk` |
| macOS | Swift, SwiftUI | Available · `.dmg` |
| Windows | Kotlin, Compose Desktop | Beta · `.exe` |
| iPhone | Swift, SwiftUI | Coming soon on TestFlight |

On Windows, SmartScreen may display a warning because the installer isn't code-signed yet.

On macOS, right-click the app and select **Open** the first time you launch it.

## Privacy

Doon is designed to keep your personal information private.

- **Offline by default.** Doon works without an account. Your data stays on your device.
- **No tracking.** No analytics, advertisements, crash reporting or tracking.
- **Optional sync.** You decide whether to enable account sync.
- **Encrypted before upload.** Synced data is encrypted locally using AES-256-GCM with a key derived from your password. The server cannot read your data.
- **Your password stays yours.** It is the only way to unlock synced data. If you forget it, nobody, including the developer, can recover that data.
- **Automatic account deletion.** Accounts unused for six months are deleted automatically.

## Building from source

Doon uses Kotlin for Android and Windows, and Swift for macOS and iPhone. Both implementations follow a shared compatibility contract to keep their behaviour consistent.

### Requirements

- JDK 21
- Android SDK
- Xcode 16 or later for iPhone builds
- WiX Toolset 3 for Windows installer builds

### Build commands

| Platform | Command |
| --- | --- |
| Android | `cd kotlin && ./gradlew :android:release` |
| Windows | `cd kotlin && ./gradlew :windows:release` |
| macOS | `swift/scripts/build-mac.sh` |
| iPhone | `swift/scripts/build-iphone.sh` |

For iPhone, you can also open `swift/iPhone/Doon.xcodeproj` in Xcode.

Build outputs are written to the `releases/` directory.

### Project structure

```text
doon/
├── assets/
│   ├── fonts/
│   └── icons/
├── contract/
│   └── compat.tsv
├── kotlin/
│   ├── android/
│   ├── shared/
│   └── windows/
├── swift/
│   ├── Sources/
│   ├── Tests/
│   └── iPhone/
└── releases/
    ├── android/
    ├── iphone/
    ├── macos/
    └── windows/
```

## Contributing

Ideas, bug reports and improvements are welcome.

Before starting work on code, please email [madebykunal@gmail.com](mailto:madebykunal@gmail.com) with a short description of what you'd like to change.

Once we've agreed on the change, you can fork the repository and open a pull request.

Bug reports and feature ideas can also be submitted through [GitHub Issues](https://github.com/madebykunal/doon/issues).

## License

Doon is **source-available, not open source**.

You are welcome to read the source code and use the official builds for personal use. Copying, modifying, redistributing or using the software and its assets to build another application requires prior written permission.

For the complete terms, see [LICENSE](LICENSE).

Fonts are distributed under the SIL Open Font License. Third-party libraries remain subject to their respective licences.
