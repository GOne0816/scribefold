# Automatic links, login motion and table entry — 1.0.45

Included in the verified 1.0.45 / Android2046 APK, installed in place on the connected Samsung SM-S711B.

## Links without an Edit/Done mode

- Tap ordinary text to edit immediately, as before.
- While the keyboard is closed and no note field is editing, tap the linked words to open a web/email destination or another note. The trailing indicator remains available, but its small icon is no longer the only tap target.
- While typing in any body block, title, table cell, Login or Details field, tapping linked words places the caret for editing instead of navigating away. Link selection and formatting keep native behavior. The trailing icon still explicitly opens the destination during editing.
- In a link-only block, tap the empty space after the line to place the caret and edit. Android Back dismisses typing using the existing behavior; there is no new reading-mode switch. Long-press block dragging remains available outside editing.

Hit testing uses the actual laid-out glyph bounds, including wrapped links, formatting fragments, Unicode text and presentation-only suffixes. Blank line-end space does not accidentally launch a link. Destination validation, current-workspace resolution, unavailable-note feedback and locked-note authentication use the existing navigation flow. History and Home previews remain noninteractive.

## Table correction

Two independent races were reproduced with failing tests:

1. A delayed keyboard composition/selection update addressed to the previous cell could overwrite the next cell. Each cell switch now receives a fresh platform text-input client ID. Queued messages/actions for the old ID are rejected, without clearing the client or hiding the keyboard. The same keyed editor and focus node remain mounted; the caret starts at the destination's end and old composition is cleared.
2. Multiple typing/Next events before a frame could build successive changes from an old parent widget snapshot, losing earlier edits. The table now stages the latest accepted immutable value synchronously before publishing. Undo/restores still replace it from the parent. Grouped link edits explicitly flush the staged final cell once.

Delta comparisons ignore map key order, preventing selection of an unchanged linked cell from creating false edits or retiring its editor. New regression coverage sends actual old-client keyboard messages, rapidly edits/navigates before a frame, opens note/table links directly, protects typing in another field, and checks wrapped mixed-style links and native selection.

Final verification: **466 Flutter tests / 121 existing goldens pass**, with no baseline regeneration. Static analysis is clean. Both table races were reproduced by failing tests before correction; the focused table suite now passes all 19 tests. New-row entry is selected immediately, including when multiple typing/Next events arrive before the next frame.

## Matching Login Details motion

Login Details now uses the same `NexaAnimatedSize` top-aligned 180 ms ease-out height animation as Details cards. Text remains at native size; folded password fields are removed immediately, and reopening restores password masking. The wrapper stays stable while focusing/typing so field focus and the keyboard connection remain intact. Reduced-motion settings bypass animation, and Find uses final geometry immediately.

## Setup

No Firebase setup, new permission, dependency upgrade, data migration or code editing is needed. The installed app was updated without uninstalling or clearing data. Samsung HoneyBoard/Hinglish testing passed seven actual keyboard Next actions: empty and prefilled destinations, new-row typing and end-of-cell appending. Keyboard visibility was confirmed at six checkpoints, with no stale-text bleed observed. Only a new synthetic QA note was used and then moved to Trash; other notes were not inspected. [Device report](device-qa/2026-11-10/keyboard-1.0.45.json).
