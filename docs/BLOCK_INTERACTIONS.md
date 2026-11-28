# Compact blocks and drag copying — 1.0.19

Historical 1.0.19 behavior. For the current short left-Copy/right-Delete swipes and compact pill, see [1.0.20 swipe polish](SWIPE_POLISH.md).

Checkbox rows now share the text line's height and baseline; automatic extra vertical padding is removed. Your manually chosen spacing remains intact. Quotes use a thin accent rail and a small quote glyph. Callouts use a soft rounded accent surface with no header row. Both retain a small whole-content copy control.

Highlights use the note's accent palette in dark and light themes, with rounded edges. Existing highlight attributes remain in stored note data. Links use a quiet accent underline and one small arrow immediately before each linked run, including links in the middle of a sentence. There is no icon background or paragraph gutter. Tap the arrow to open the destination; tap/hold the words to edit/select them. Adjacent styled fragments of the same link share an arrow. Link editing remains in Text formatting → Link.

Callout no longer detects email/password fields or offers value-only copy actions. Existing text is preserved. Use the separate **Login details** block for platform, ID and password fields. Whole-Callout copies continue to use Android's sensitive-clipboard flag, so old Callouts containing secrets do not expose them in Android's clipboard preview.

## Copy a complete block to another note

1. Finish editing the block (keyboard-down action in the pill, or tap outside its text).
2. Hold its reading surface for about 650 ms. Delete appears on the left and Copy on the right, beside the dragged line. Move vertically to reorder as before.
3. Drag right into Copy. The circle grows and shows “Release to copy.” Release there. The original block stays in place.
4. Open another note. Open **Copy and paste → Paste block** in its pill. A focused empty Text block is replaced; otherwise the copy is inserted after the focused block and its children, or at the note's end if none is focused.
5. Undo/Redo treats the paste as one action. The copy includes block type, rich text, checklist state, spacing, Login details and nested children. Each pasted block receives a new ID.

An accessible **Copy block** action also appears in the main pill when a block is active. The temporary “Block copied” notice offers Paste in the current note and expires after three seconds. Drag left into Delete to remove a block and its children, with Undo available. Leaving either target cancels that action; releasing elsewhere preserves ordinary reordering.

This is a private, in-app session clipboard. It carries typed block data between notes in the current workspace, not to other apps or devices. It clears when the app closes or the account changes. It never writes Login details to the system clipboard as part of block copying. Use the existing text-copy buttons when you want plain text in another app.

## Update and check

Install `releases/Nexa-Notes-1.0.19-Android.apk` as **Update**, without uninstalling. No Firebase setup, rule publication, code editing or new Android permission is required. Use the same Google account for existing synced notes. Check native keyboard selection, browser opening and hold/drag target reach on your phone after updating.

The app uses a pinned local Flutter Quill 11.6.0 source copy. The small presentation/gesture/lifecycle patch is documented in `third_party/flutter_quill/NEXA_PATCH.md`; stored Delta and note JSON remain compatible. Regression coverage includes Unicode caret mapping, wrapped links, real selection-handle drags, live IME composition, account changes and typed subtree paste/Undo.

## Reviewed captures

[Dark editor](visual-qa/compact-blocks-dark.png) · [Light editor](visual-qa/compact-blocks-light.png) · [Copy target](visual-qa/drag-copy-hover.png). These are Flutter widget renders with bundled fonts; they do not show a physical Android keyboard.
