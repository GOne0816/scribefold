# Scribefold

Scribefold is an Android app for notes and journals. Write offline, organize notes with labels, and connect Google when you want sync across devices.

[Download Scribefold for Android](https://github.com/GOne0816/scribefold/releases/latest) · [What changed since 1.0.50](docs/RELEASE_1.0.70.md)

![Scribefold Saved Views and slash commands on phone mockups](docs/media/scribefold-library-editor.png)

## What you can do

- Write notes and dated journal entries in the same library. Add checklists, headings, quotes, code, tables, photos and other blocks.
- Add a Calendar block for events, date ranges, day goals and repeating cycles. Schedule reminders for notes or dated events.
- Type `/` on a blank text line to add a block, and use Backlinks to find notes that link to the one you are reading.
- Find and organize notes with search, labels, pins, Saved Views, Archive and Trash. Open Saved views, Templates and Manage labels from the Library button in search. Review and restore previous versions.
- Add collapsible Details and Login cards. Tap a field or a Calculation result to copy it.
- Write offline and optionally sync with the same Google account on your Android devices.
- Protect notes with the master PIN and supported fingerprint authentication. Google recovery uses the linked account.
- Use Light, Dark or System appearance, enable AMOLED black and choose global or per-note colors.
- Share individual notes or export ordinary notes as Markdown. Image exports can include a ZIP.

## App previews

![Scribefold Calendar reminders and note backlinks on phone mockups](docs/media/scribefold-reminders-backlinks.png)

The mockups use app screens rendered with fictional notes. [Appearance](docs/media/settings.png) · [Android startup](docs/media/android-startup.png) · [Templates](test/goldens/templates-dark.png) · [Details cards](test/goldens/details-payment-face-dark.png)

## APK downloads

![Daily APK downloads and cumulative total](docs/media/apk-downloads.svg)

[View snapshot data](docs/metrics/apk-downloads.json) · [Daily workflow](https://github.com/GOne0816/scribefold/actions/workflows/apk-downloads.yml)

The chart counts APK downloads from public GitHub releases. Historical downloads are included in the starting total. Daily bars show the change between consecutive snapshots taken in India Standard Time.

## Documentation

- [User guide](docs/USER_GUIDE.md) covers notes, journaling, backups, sync, privacy and appearance.
- [Developer setup](docs/DEVELOPMENT.md) covers local builds, testing, Firebase and release signing.
- [Firebase setup](docs/FIREBASE_SETUP.md) covers setting up your own Google sign-in and sync project.
- [Architecture and data](docs/DEVELOPMENT.md#architecture-and-data) covers storage, sync, and encryption.
- [What changed in 1.0.70](docs/RELEASE_1.0.70.md) covers updates since 1.0.50.
- [What changed in 1.0.50](docs/RELEASE_1.0.50.md) covers updates since 1.0.43.
- [Release history](https://github.com/GOne0816/scribefold/releases) lists updates, Android APKs and their SHA-256 checksums.

The [notes on tables](docs/TABLE_BLOCKS.md), [editor controls](docs/EDITOR_PILL_USABILITY.md), and [security design](docs/MASTER_LOCK.md) include inherited implementation history. Bundled fonts and Flutter Quill retain their respective notices under `assets/fonts/` and `third_party/flutter_quill/`.
