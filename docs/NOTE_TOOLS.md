# Note tools — 1.0.43+

This update adds note links, templates, quick arithmetic and label management. Table calculations and the Locked section are available in 1.0.44; see [their guide](TABLE_CALCULATIONS.md). Included in APK 1.0.43, now built and verified. Installed in place through wireless debugging on Samsung SM-S711B. It needs no new cloud collection, Firebase setup, native permission or account sign-out.

## Link notes

Select text (or place the caret), choose **Text formatting → Link → Link to a note**, and search the note picker. It excludes the current note and Trash; archived notes can be linked. The existing trailing inline arrow opens the linked note inside Nexa. Back returns to the source note. The destination keeps its own accent and the existing smooth route transition.

A locked destination still uses the existing master PIN/fingerprint unlock flow. Links do not copy a destination's body or bypass encryption. Removed, missing or not-yet-synced destinations show a short explanation. Links store stable note IDs in normal rich-text link attributes, so they travel with note sync/history, tables, block copy/paste and encryption. They resolve in the current signed-in workspace. Display text is a saved caption; renaming a target does not automatically change that caption. `nexa://note/...` destinations are internal Nexa references, not web URLs intended for other Markdown readers.

## Reuse templates

- **Note options → Save as template** saves a whole note blueprint.
- **Copy and paste → Save block as template** saves the active block and its children.
- **Home → Library tools → Templates** creates a new note from a saved blueprint.
- **Editor + → Templates** inserts template blocks at the current position. One Undo removes the insertion.
- Use a template's options to rename or delete it. Deleting a template never deletes notes created from it.

Templates are device-local and scoped to the current account (including a separate guest library). They do not sync to Google and are not a reinstall backup. Notes created from them use ordinary note sync. The library explicitly states this scope.

Templates preserve normal text/formatting, Details headings and row labels, Login platform names, table structure/header cells, nesting and spacing. They clear Details values, Login account/password fields, table body cells and checklist completion. Images are excluded because image assets belong to the source note. Normal text is retained as explicitly saved by the user. Locked note editors do not offer template saving, keeping protected content out of the device-local template library. Templates have independent note/block IDs and detached JSON, and changes to a copy do not change the blueprint or original note. Up to 100 templates per workspace; names have an 80-character limit.

Storage uses account-specific files and the existing serialized atomic-replacement queue. Concurrent template changes cannot overwrite each other. Libraries close on account changes, and delayed dialog results cannot write into a different workspace.

## Quick calculation

Choose **+ → Calculation**. Type decimal numbers, `+`, `-`/`−`, `*`/`×`, `/`/`÷`, brackets and postfix `%`. The result updates locally while typing; a compact copy icon copies the displayed result only. Enter moves to a normal text block. Formatting, splitting and merging are disabled for calculation blocks so unrelated prose cannot silently become part of an expression.

Examples:

- `(1250 + 350) × 2` → `3200`
- `0.1 + 0.2` → `0.3`
- `200 × 10%` → `20`
- `200 + 10%` → `200.1`

**Percent means divide the preceding number/bracketed expression by 100.** There is no implicit percentage-addition rule. Division results are rounded to 12 decimal places; copying uses that same displayed result. This is a basic arithmetic block, not a spreadsheet formula engine, currency converter or financial calculator.

The parser has no `eval`, network calls or background work. It uses exact decimal fractions internally, a 512-character input limit, a nesting limit and bounded integer sizes. Invalid/incomplete expressions, division by zero and oversized results show inline guidance. Large numeric identifiers in ordinary text/Details are never interpreted as calculations. Expressions remain portable text deltas inside notes, preserving ordinary autosave, undo, find, sync, history, encryption and export. Home uses a subdued expression/result preview and Markdown export includes the result.

## Manage labels

Use **Home → Library tools → Manage labels**. Rename a label or delete it after confirmation. Renaming to an existing label merges membership without duplicates. Operations update normal notes, Archive, Trash and saved template labels; notes themselves are kept. Updated notes use the existing outbox/sync path. Immutable historical revisions retain their original labels; explicitly restoring a version can restore its old labels.

Labels inside encrypted notes stay private and unchanged. Unlock a note to edit its private labels through its existing label picker. No unlock prompt is silently triggered by global label management. Renaming/deleting a label is separate from changing only one note's membership in **Edit labels**.
