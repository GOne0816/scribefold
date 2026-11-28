# Photos and block merging — 1.0.37

## Add or replace an image

1. In the editor, use **+ → Image**, tap an empty image block, or tap the small **Replace image** icon on an existing image.
2. Choose **Gallery**, **Google Photos**, or **Files** in the compact source sheet.
3. Pick one photo in that app. Nexa copies and optimizes the selected image into its existing private image storage; the note saves automatically. Cancel leaves an existing image unchanged.

**Gallery** opens Android's photo picker with photos/albums on supported devices. AndroidX falls back to the document picker on older unsupported devices. **Google Photos** opens the installed Photos app directly; if it is unavailable, Nexa offers a clear message and you can retry with Gallery or Files. Cloud photos may need a connection. No new photo-library/storage permission or Firebase sign-in/setup is required. The existing image compression, local/offline storage, Google sync, locked-note handling, copy/export and full-width layout are retained.

The picker uses the [Android photo-picker contract](https://developer.android.com/training/data-storage/shared/photo-picker). Only the selected image URI is imported; no gallery indexing or background photo scan was added.

## Merge two blocks

1. Tap one text-based block to select/edit it.
2. In the pill, open **Block actions** (sliders), then **Merge blocks** (converging arrows).
3. Choose **Merge with previous block** or **Merge with next block**. The top/bottom arrow points toward the neighbor to combine.

The result keeps the **upper block's type and ID**, both blocks' text in document order, their inline formatting, line breaks and intentional blank lines. The lower block's trailing spacing is retained. The caret moves to the join, and **one Undo** restores both original blocks. Redo and autosave work normally.

Text, headings, Quote, Callout, Code, bullet/numbered lists and compatible checklist blocks support merging. Bring nonadjacent blocks together with drag or Move up/down first. Blocks must be at the same indentation; a parent is not merged into its child. Children belonging to the lower block remain with the result. Two checklist blocks must have the same checked state. Images, tables, login details and dividers stay separate. Unavailable directions are disabled. For different compatible types, the upper container wins; change the result's type afterwards if desired.

## Setup and verification

Install the APK as **Update** without uninstalling/clearing storage. No Firebase Console, SHA, config file, rule, schema or note migration step is needed. Existing notes, account and master lock remain in place. File explorer is not opened by the update workflow.

- 369 Flutter tests and 93 golden captures pass; static analysis is clean.
- 39 Android tests pass, including the modern picker intent, older-device fallback, explicit Google Photos/Files sources, cancel and busy handling.
- Merge tests cover both directions, multiline Unicode/formatting, unchanged source blocks, nesting/checklist protection, autosave/reopening and one-step Undo/Redo.
- Source-sheet tests cover every route and cancel. Image integration covers successful Gallery import, replace cancel, closing the source sheet, unavailable Photos, retaining the old image, Undo/copy/export and both themes.
- The phone's Gallery and Google Photos selection activities resolve successfully. No private photos were viewed/selected by the agent. Existing Home rendering and smooth note navigation are unchanged from 1.0.36.

![Image sources in Dark](../test/goldens/image-source-dark.png)
![Image sources in Light](../test/goldens/image-source-light.png)
