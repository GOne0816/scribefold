# Plain checkboxes and compact linked blocks — 1.0.18

This describes the historical 1.0.18 release. For the current compact frames, inline link arrows and drag-copy controls, see [1.0.19 block interactions](BLOCK_INTERACTIONS.md).

Checkbox rows no longer have a filled background or border, in the editor, version preview or home cards. Tapping toggles only the rounded square; the off-center rectangular tap ripple is removed. The tick stays aligned to the first text line. Nested continuation text uses the same text column after removing the old row inset. Completed text and Undo keep working.

Quote and Callout use 11 px labels and 30 px copy controls, with reduced top/side padding and a small header-to-content gap. Code retains its existing header. Whole-block copying, legacy account/password copying, exact whitespace and temporary inline feedback are unchanged.

Linked text has an accent-tinted background with a dotted underline, keeping it visually distinct from monospace inline code. A small launch icon appears before the text of a linked block. Tap it to open a single website directly (or the email app for a mailto link), in reading or editing mode. Multiple distinct destinations in one paragraph open a compact chooser. Adjacent styled fragments and repeated destinations share launch targets. The chooser stays above the keyboard.

The decoration does not insert icon characters or embeds into the note. Editor text offsets, copied content, search, Markdown export, autosave and synced history remain unchanged. The editable subtree stays mounted when a link is added or removed. Existing Link editing and native selection controls remain available.

Install 1.0.18 as an Update over the existing app, without uninstalling. No Firebase configuration, rules publication, model migration, permission or dependency change is needed. Check the controls with the phone keyboard and browser after updating; automated and build checks are recorded in VALIDATION.md.
