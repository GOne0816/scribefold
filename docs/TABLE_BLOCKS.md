# Table blocks — Android 1.0.31

Included in [Nexa Notes 1.0.31](../releases/Nexa-Notes-1.0.31-Android.apk), alongside Find inside a note and the image viewer. Install as Update without uninstalling.

## Use a table

1. In a note, open the pill's **+ → Table** icon. A 2×2 table appears, with a subtly tinted header row. `/table` opens the same type command. An empty text block is reused; adding a table beside filled content preserves that content.
2. Tap a cell to type. Text wraps and the entire row grows to fit its tallest cell. Each table scrolls horizontally within the document when its columns exceed the available width. Font scaling increases the minimum column width to keep text readable.
3. The keyboard's **Next** action moves through cells in row order. At the final cell, it adds a row and focuses its first cell. Physical Tab / Shift+Tab navigate forward/backward. Cells accept pasted multiline text or a physical **Shift+Enter** line break. The redundant global line-break pill command was removed in 1.0.39; keyboard Next still navigates cells.
4. The main pill shows **Table tools** while a table is selected. Its scrolling icon rail contains Add row below, Add column right, Header row, Next/Previous cell, cell alignment, Add row above/column left, and Remove row/column. The fixed double-back arrow returns to the usual tools. Tools have accessible labels/tooltips.
5. **Text formatting** applies Bold, Italic, Underline, Strike, Highlight, Inline code and Link to the selected cell's text. The existing Link dialog and trailing browser-open icon are reused. Alignment applies to the selected cell's paragraphs.
6. Use **+ → Text** to continue writing after the table. Selecting another block changes the pill context. Finish editing dismisses the keyboard; in reading mode a hold uses the existing vertical reorder / left-Copy / right-Delete gestures on the entire table.

Tables have 1–50 rows and 1–12 columns. Inserting past those bounds is disabled, and the final row/column cannot be removed. These bounds keep the initial phone-focused feature predictable. Row/column removal and other edits support Undo/Redo. Copy block/Paste block preserves the full table and formatting across notes; copied blocks receive a new block ID.

## Data, backup and previews

Each table is a normal `kind: table` note block with a `table` payload containing `hasHeader` and a rectangular `rows` array. Each cell has a stable ID and text-only Quill Delta, preserving inline styles, line breaks and paragraph alignment. Tables remain inside the existing note/history JSON, so local autosave, the durable upload outbox, whole-note conflict resolution and Google version history use the same paths.

Cell text participates in Home search and Share note's tab/newline-separated text. Home cards render a bounded first-three-rows/first-three-columns preview; the editor and history preview show the complete table. Only the selected cell owns a live rich-text editor; other cells use read-only spans.

Markdown export includes an HTML `<table>` section so optional headers, multiline cells, basic styles and alignment survive without inventing a header row. Cell text and link attributes are escaped; browser destinations use the existing URL validator. Existing image ZIP exports can contain the same table markup.

## Manual steps

- No Firebase Console action, rule publication, CLI login, dependency installation or Android permission is needed for the already configured project. The table is nested note JSON, supported by the existing owner-only note/history rules.
- Install the 1.0.31 APK as Update, or run `flutter run` with a development device configured. There are no application code edits to make.
- Update other devices to 1.0.31 before syncing notes containing tables. This version reads the corrected cloud row format as well as original local tables. Install as Update without uninstalling, and wait for Synced before clearing app data when using Google backup.

## Verification

The table's focused domain and UI tests cover portable data, shape validation, rich/multiline content, structural bounds, offline persistence/restart/upload/second-device-style restore, headerless export and escaping; cell keyboard navigation, formatting/links/alignment, row/column removal with Undo, inter-note clipboard, hold-copy/reorder/delete, safe focus/selection dismissal, code preservation, slash commands and large-text keyboard visibility.

Dark/light editor and Home previews were reviewed at full size. The full regression/analysis result is recorded in [VALIDATION.md](VALIDATION.md). The original table milestone used an in-memory cloud transport. Version 1.0.31 adds real SDK parser/emulator transport checks and verified current-account sync on the phone; live cross-device restoration and OEM keyboard/selection checks remain separate.

![Dark table editor](visual-qa/table-editor-dark.png)
![Light table editor](visual-qa/table-editor-light.png)


## 1.0.28 keyboard continuity

Next, contextual Next and tapping a different cell reuse the same keyed editor subtree, focus node and controller. The live document changes to the selected cell without hiding/clearing the Android text input connection. Outside taps distinguish the entire table from external page space. A regression checks Next, taps and newly added rows against the platform-input log; actual OEM keyboard behavior remains a phone check.


## 1.0.29 composing-state correction

Switching cells clears the previous editor's internal IME composition and explicitly sends the destination value before and after reparenting. This prevents the last cell's content from appearing in an empty or populated destination until typing. The same editor, focus and Android input connection remain open. Regression tests assert visible text before typing, cleared composing ranges, unchanged source/destination contents and no keyboard hide/clear-client event. This correction is included in the downloadable 1.0.29 APK; physical OEM keyboard verification remains pending.

## 1.0.31 Firestore table correction

Firestore Standard rejects arrays directly inside arrays. The original `rows: [[cell, cell], ...]` table payload therefore failed native serialization before upload and could hold up the remaining current-note queue. Uploads now wrap each row as `{cells: [cell, cell]}`. Downloads accept row maps and original local row lists. Local JSON, cell IDs, rich text, clipboard, encryption plaintext and immutable history fingerprints retain their existing representation; no destructive migration is needed.

The same deterministic fixture is checked against the Dart upload codec, the pinned Android SDK's actual write parser, and an owner-authenticated emulator write/read. The old shape reproduces native rejection; the new shape passes. No production rule or database configuration change is required. See [sync diagnosis](SYNC_RECOVERY.md) for phone validation results.

Reference: [Firestore supported data types](https://firebase.google.com/docs/firestore/manage-data/data-types).
