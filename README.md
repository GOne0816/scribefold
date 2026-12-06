# Scribefold

Scribefold is an Android app for notes and journals. Write offline, organize notes with labels, and connect Google when you want sync across devices.

[Download Scribefold for Android](https://github.com/GOne0816/scribefold/releases/latest) · [What changed since 1.0.43](docs/RELEASE_1.0.50.md)

![Scribefold on three phone mockups showing the notes library, editor and settings](docs/media/scribefold-overview.png)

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

## Screenshots

| Library | Editor | Appearance |
| --- | --- | --- |
| ![Notes library with fictional notes](docs/media/library.png) | ![Editor showing a checklist and quote](docs/media/editor.png) | ![Appearance settings showing the Violet accent](docs/media/settings.png) |

[Writing mockup](docs/media/scribefold-writing.png) · [Android startup screen](docs/media/android-startup.png)

[Library menu](test/goldens/library-menu-compact.png) · [Template grid](test/goldens/templates-dark.png) · [Label grid](test/goldens/manage-labels-dark.png) · [Details Card](test/goldens/details-payment-face-dark.png)

The three app screenshots use fictional notes rendered from the app. The startup image was captured on a Samsung phone.

## Documentation

- [User guide](docs/USER_GUIDE.md) covers notes, journaling, backups, sync, privacy and appearance.
- [Developer setup](docs/DEVELOPMENT.md) covers local builds, testing, Firebase and release signing.
- [Firebase setup](docs/FIREBASE_SETUP.md) covers setting up your own Google sign-in and sync project.
- [Architecture and data](docs/DEVELOPMENT.md#architecture-and-data) covers storage, sync, and encryption.
- [What changed in 1.0.50](docs/RELEASE_1.0.50.md) covers updates since 1.0.43.
- [Release history](https://github.com/GOne0816/scribefold/releases) lists updates, Android APKs and their SHA-256 checksums.

The [notes on tables](docs/TABLE_BLOCKS.md), [editor controls](docs/EDITOR_PILL_USABILITY.md), and [security design](docs/MASTER_LOCK.md) include inherited implementation history. Bundled fonts and Flutter Quill retain their respective notices under `assets/fonts/` and `third_party/flutter_quill/`.
