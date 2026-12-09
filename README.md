# Scribefold

**A notes and journaling app for Android.** Capture ideas, organize your notes, and write offline. Connect a Google account when you want to sync across devices.

### [Download Scribefold for Android](https://github.com/GOne0816/scribefold/releases/latest)

Android 7.0 or later · Google sign-in is optional

| Home | Editor | Checklist |
| --- | --- | --- |
| ![Notes library](docs/media/scribefold-current-home.png) | ![Scribefold editor](docs/media/scribefold-phone-editor.png) | ![Checklist in Scribefold](docs/media/scribefold-checklist-latest.png) |

*Home is a test-rendered preview; editor and checklist were captured on an Android phone. All notes shown are examples.*

## Make space for your ideas

- **Write your way:** Create notes and journal entries with headings, checklists, quotes, code, tables, photos, and more. Type `/` on a blank line to find blocks.
- **Find things again:** Use search, labels, pins, saved views, and backlinks to organize and navigate your notes.
- **Plan ahead:** Add calendar blocks and reminders for notes or dated events.
- **Keep writing offline:** Start on your device without an account, or sign in with Google to sync across your Android devices.
- **Protect selected notes:** Lock and encrypt notes with a master PIN and supported fingerprint authentication.
- **Make it yours:** Choose light or dark mode, AMOLED black, and colors for your notes.
- **Take your writing with you:** Share notes or export ordinary notes as Markdown, with a ZIP option for images.

## Install on Android

1. Open the [latest release](https://github.com/GOne0816/scribefold/releases/latest) and download the `.apk` file under **Assets**.
2. Open the downloaded file. Android may ask you to allow installations from your browser or file manager.
3. Open Scribefold and choose **Start on this device**, or **Continue with Google** if you want sync.

Local-only and unsynced notes do not have a cloud backup. Before changing devices, check that notes are synced or export the notes you need. See the [user guide](docs/USER_GUIDE.md) for backup and recovery details.

## Explore the app

The screenshots above show the current note library and editor.

[User guide](docs/USER_GUIDE.md) · [Latest release](https://github.com/GOne0816/scribefold/releases/latest)

## APK downloads

![Daily APK downloads and cumulative total](docs/media/apk-downloads.svg)

[View snapshot data](docs/metrics/apk-downloads.json) · [Daily workflow](https://github.com/GOne0816/scribefold/actions/workflows/apk-downloads.yml)

The chart counts APK downloads from public GitHub releases. Historical downloads are included in the starting total. Daily bars show the change between consecutive snapshots taken in India Standard Time.

## Documentation

- [User guide](docs/USER_GUIDE.md) — notes, sync, backup, privacy, and appearance.
- [Developer setup](docs/DEVELOPMENT.md) — local builds, testing, Firebase, and signing.
- [Firebase setup](docs/FIREBASE_SETUP.md) — configure your own Google sign-in and sync project.
- [Architecture and data](docs/DEVELOPMENT.md#architecture-and-data) — storage, sync, and encryption.
- [What changed in 1.0.70](docs/RELEASE_1.0.70.md) — updates since 1.0.50.
- [What changed in 1.0.50](docs/RELEASE_1.0.50.md) — updates since 1.0.43.
- [Release history](https://github.com/GOne0816/scribefold/releases) — updates and Android APKs.

## Feedback

Tried Scribefold? [Open an issue](https://github.com/GOne0816/scribefold/issues) to report a problem, suggest an improvement, or share what you would like to see next.

The [notes on tables](docs/TABLE_BLOCKS.md), [editor controls](docs/EDITOR_PILL_USABILITY.md), and [security design](docs/MASTER_LOCK.md) include inherited implementation history. Bundled fonts and Flutter Quill retain their respective notices under `assets/fonts/` and `third_party/flutter_quill/`.
