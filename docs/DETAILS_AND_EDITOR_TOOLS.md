# Details and editor tools — 1.0.42

## Foldable card view

Filled Details blocks start as compact cards with a title, field count and subtle accent pattern. Tap the card header or down arrow to view its values; tap the up arrow to fold it again. The pencil opens editing directly from either state. New empty cards open ready for input. The checkmark finishes editing and keeps values visible for copying.

Reading folds are remembered while scrolling through the current note; reopening a note starts compact again. Find temporarily reveals the currently matched card's fields and restores its prior fold choice when closed. Folding is presentation-only: it does not update the note timestamp, create a version or sync another change.

The card uses an opaque gradient and three static strokes. No blur, image assets, shader masks, moving backgrounds or extra shadows. Collapsed cards do not mount their rows, expanded reading rows have no text controllers/focus nodes, and editor fields mount only while editing. Short height animation is used for reading folds; typing and Find use immediate geometry for caret/match placement. The system reduced-motion preference bypasses the animation.

## Name a Details block

Tap the pencil, then edit the heading that says **Details**. Give each block its own name, such as **Amazon Pay ICICI Credit Card**, **Union Bank Debit Card**, or **Aadhaar & PAN**. Tap the checkmark to finish. The name autosaves; blank headings display **Details** again. Long names wrap in the reading view, and Keyboard Next from the heading enters the first row without dismissing the keyboard.

Names remain attached when adding/removing rows, copying/pasting the whole block, syncing, restoring history or locking a note. They appear in Home previews, search/find and Markdown export. Row copy icons still copy only their own values. Existing unnamed blocks load as before without a migration.

## Copy only the value

Use **+ → Details** for a compact list of label/value rows. Fill in your own labels (for example Holder, Reference, Website) and values. Tap the checkmark to finish editing. Each row has a small copy icon; it copies **only that row's value**, preserving leading zeros, spaces and punctuation. Feedback appears in the icon without showing the copied content. Android marks these clipboard copies as sensitive to suppress its clipboard preview.

Tap the pencil to edit again; the small + adds a row and the minus removes one. Keyboard Next goes from Label to Value and then to the next row, adding a row at the end. The keyboard stays open. Values wrap naturally; there are no large Copy buttons. Up to 100 rows fit in a block. Undo/Redo includes row edits and removal.

To convert existing plain text, tap its block and choose **+ → Details**. Every nonempty line must be in `Label: Value` form. Values may contain additional colons, such as URLs. Mixed prose or other structured block types are retained, and a new Details block is added beside them instead. Choosing another type while editing Details also inserts a separate block, preserving its fields. One Undo reverses a conversion.

Details works with autosave, local storage, Firestore, version history, search/find, note locking and Markdown export. A whole Details block can be copied through the app's private block clipboard and pasted into another note. Hold/swipe copy/delete, drag/reorder and Undo work as with other blocks. Split/Merge and rich text formatting apply to text blocks, not structured fields. Login Details remains the password-specific type with its existing hidden-password behavior.

Generic Details fields have the same visibility as ordinary note text: they appear in previews, search and exports. Existing master note locking also protects these fields when a note is locked. No automatic lock or new recovery flow is introduced.

## A smaller pill

The root has five fixed icons: **+ / Text formatting / Block actions / Copy and paste / Finish editing**. Clipboard availability no longer inserts another root button or shifts the row.

- **+**: choose a block type, including Details. Text remains selected by default.
- **Text formatting**: Bold, Italic, Underline, Link, Highlight, Inline code, Strike.
- **Block actions**: Move up, Move down, Split at cursor, Merge, Nesting and spacing.
- **Nesting and spacing**: Add child, Indent, Outdent, More spacing, Less spacing.
- **Copy and paste**: Copy a complete block, Paste a copied block. This is separate from a Details row's value-only copy.

The fixed double-back arrow returns to the parent group. Short submenus use only the width they need; long type/format rows can still scroll. Every icon has an accessibility name/tooltip. The fixed +/back control stays outside the clipped scrolling rail. Contextual Table tools are retained.

The redundant **New line in block** command is removed. Enter still inserts a line in Text, Heading, Code, Quote and Callout. A second Enter on the trailing empty line exits into a plain text block. List Enter continues the list; Shift+Enter remains a soft break with a hardware keyboard. **+ → Text** inserts a separate text block immediately; Split separates an existing block at the cursor.

## Setup

No Firebase Console, SHA key, config, permission or sign-in step is needed. Details rows are maps within the existing note blocks list; no Firestore rule or deployment change is required. Local notes and lock data do not need migration. Use the updated app on other devices before editing notes containing the new Details type.
