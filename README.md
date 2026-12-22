# Scribefold

Scribefold is a notes and journaling app for Android. Capture ideas, turn plans into checklists, and find your notes again with search, labels, and saved views. You can write offline and choose whether to sync with Google.

**[Download Scribefold for Android](https://github.com/GOne0816/scribefold/releases/latest)** · [User guide](docs/USER_GUIDE.md) · [Contribute](#for-developers)

![Three Scribefold phone mockups showing the notes library, a checklist, and the block picker](docs/media/scribefold-ui-phone-mockup.jpg)

*The library preview uses test data. The checklist and block picker were captured on an Android phone using sample notes.*

## For Android users

### Install Scribefold

The APK supports ARM64 phones running Android 7.0 or later.

1. Open the [latest GitHub release](https://github.com/GOne0816/scribefold/releases/latest) and download the Android APK.
2. Open the downloaded file and follow the prompts. Android may ask you to allow installations from the browser or file manager you used.
3. Open Scribefold and choose **Start on this device** to write offline without an account, or **Continue with Google** to sync across Android devices.

### Write your first note

1. Tap **New note**, give it a title, and start writing. Scribefold saves your changes as you type.
2. Tap **+ Insert** to add a block such as a heading, checklist, quote, table, or photo. You can also type `/` on a blank line to find a block. Try `/check` to add a checklist.
3. Return to **My notes**. Search for a word from your note or use labels, pins, and saved views to organize notes you want to revisit.

You can also set reminders, use backlinks to navigate between related notes, lock selected notes with a master PIN or supported fingerprint, and switch between light, dark, and AMOLED themes. See the [user guide](docs/USER_GUIDE.md) for more workflows.

### Inline calculations

Type `Protein 3150+1699=` in a text block or checklist. Scribefold keeps the label and completes the line as `Protein 3150+1699 = 4849`.

The editor, Calculate blocks, and table totals use [inline_math_engine on pub.dev](https://pub.dev/packages/inline_math_engine). [Try the interactive web demo](https://gone0816.github.io/inline_math_engine/) to change the numbers, see the result, and copy the Dart code without installing anything.

### Updates, backups, and feedback

- **Update the app.** Download the new signed APK and install it over your existing Scribefold installation. Android requires a matching signing certificate. See the [release history](https://github.com/GOne0816/scribefold/releases) for changes and APK checksums.
- **Keep a backup.** Local-only and unsynced notes do not have a cloud backup. Before switching phones, confirm sync has finished or export your notes. See the [backup and recovery guide](docs/USER_GUIDE.md#sync-and-backup).
- **Share feedback.** [Open an issue](https://github.com/GOne0816/scribefold/issues) for a bug or feature request. For a bug, include your Scribefold version, Android version, and the steps to reproduce it.

<details>
<summary>GitHub APK download stats</summary>

![Daily APK downloads and cumulative total](docs/media/apk-downloads.svg)

[View snapshot data](docs/metrics/apk-downloads.json) · [Daily workflow](https://github.com/GOne0816/scribefold/actions/workflows/apk-downloads.yml)

The chart counts APK downloads from public GitHub releases. Historical downloads are included in the starting total. Daily bars show the change between snapshots taken in India Standard Time.

</details>

## For developers

### Run Scribefold locally

Install Flutter 3.47.7 or newer with Dart 3.13.5 or newer, set up the Android SDK, and connect an Android phone or start an emulator. Fork the repository if you plan to open a pull request, then clone your fork.

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter run
```

Choose **Start on this device** to develop and test locally. For work on sign-in or sync, use your own Firebase project. The [developer guide](docs/DEVELOPMENT.md) covers prerequisites, tests, and Android signing. See also the [Firebase setup guide](docs/FIREBASE_SETUP.md).

### Contribute

Read the [contribution guide](CONTRIBUTING.md) for setup, testing, and pull request details.

1. Browse the [open issues](https://github.com/GOne0816/scribefold/issues) for a bug or improvement. For a larger change, describe the idea in an issue so it can be discussed before implementation.
2. Create a branch in your fork and keep your change focused. Run `flutter analyze` and `flutter test`. If you change Firebase rules, follow the emulator test steps in the [developer guide](docs/DEVELOPMENT.md#tests).
3. Open a [pull request](https://github.com/GOne0816/scribefold/pulls) with the problem, what changed, and how you verified it. Include a screenshot or short recording for visible UI changes.

Start with the [architecture and data guide](docs/DEVELOPMENT.md#architecture-and-data) to find your way around the code. The [table implementation notes](docs/TABLE_BLOCKS.md), [editor controls](docs/EDITOR_PILL_USABILITY.md), and [security design](docs/MASTER_LOCK.md) document individual areas. Bundled fonts and Flutter Quill retain their respective notices under `assets/fonts/` and `third_party/flutter_quill/`.

## License

Scribefold's original source code and documentation are available under the [MIT License](LICENSE). Bundled fonts and Flutter Quill are distributed under the terms in their respective notices in [assets/fonts](assets/fonts/) and [third_party/flutter_quill](third_party/flutter_quill/LICENSE).
