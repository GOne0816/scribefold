# Scribefold 1.0.43

This release includes the updates since [1.0.29](https://github.com/GOne0816/scribefold/releases/tag/v1.0.29). Android build 45, package `com.scribefold.notes`.

## Home and Library

- The Library opens from the book icon at the right end of search. Templates and Manage labels have searchable two-column grids with item actions.
- Archive, Locked Notes, and Trash use stable header spacing and a Back to notes control.
- Auto sizing keeps short previews in a single column when two columns fit. Untitled cards leave out the title area. Use **Note options → Use today as title** to date an untitled note.
- Locked previews center the lock icon and unlock prompt. Details and login previews follow the note’s accent.

## Editor

- Details blocks have collapsible card faces, including debit and credit cards, bank accounts, Aadhaar and PAN. They use the note’s accent and fill the editor width. Tap a value to copy it or expand the card to edit.
- Login cards have a simpler collapsible layout. Quote and Callout blocks have distinct styling, and code blocks use the updated corner radius.
- Tap a Calculation result to copy it. Hold a reading block and swipe left to copy supported text to Android’s clipboard.
- The note options menu keeps search, history, labels, templates and lock actions close to its trigger.

## Trash

Choose 7, 14, 30, or 90 days in **Settings → Trash retention**. Trash cards show the time remaining before permanent deletion.

## Android download

[Download the signed ARM64 APK](https://github.com/GOne0816/scribefold/releases/download/v1.0.43/scribefold-1.0.43-android.apk). Requires Android 7.0 or later. The APK uses the same signing certificate as 1.0.29. The in-place update to 1.0.43 and app launch were verified on a Samsung Galaxy S23 FE.

SHA-256 `b6c717201ba976b68a56ab51de21cec08ece649f1c9c740eba6ca9319ec6add0`

[Library preview](../test/goldens/library-menu-compact.png) · [Templates](../test/goldens/templates-dark.png) · [Manage labels](../test/goldens/manage-labels-light.png) · [Details Card](../test/goldens/details-payment-face-dark.png)

[Full source comparison](https://github.com/GOne0816/scribefold/compare/v1.0.29...v1.0.43)
