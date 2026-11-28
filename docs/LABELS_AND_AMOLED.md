# Existing labels, note transitions and AMOLED black — 1.0.24

## Add notes to an existing label

- **One note:** open it → **… → Edit labels**. Pick existing labels and tap **Apply**. Current labels start checked. Search finds names without retyping them.
- **Several notes:** hold a home card, select more cards, then tap **Labels** in the selection pill. A dash means a label is on some selected notes. Tap to add it to all; uncheck to remove it from all. Only touched labels change, preserving each note's unrelated labels.
- **New note inside a label:** select that label's home filter chip, then tap **+**. The new draft starts with that label before the first edit.

The picker lists labels used in Notes and Archive. To create one, type its name into **Find or create a label**, tap **Create**, then **Apply**. Comma-separated new names can be created together. **Cancel** discards picker changes. The editor's Undo can undo a label edit.

Labels retain the existing `labels[]` storage format, local autosave and Google sync. Batch changes re-read each current note before writing, preserving other changes while the picker was open. The picker closes on account change. Its scrollable content and fixed action row keep Apply above the keyboard, including short landscape layouts.

## Correct note color while opening

The route canvas uses the selected note's paper color from its first built frame. The shared card/editor Hero captures the note's theme explicitly for the overlay, so its controls and text do not inherit default violet during the flight. The existing soft fade remains.

Automated checks sample opening frames for Cyan, Pink and Amber in Dark, Light and AMOLED. Physical phone rendering still needs checking after installing.

## AMOLED black

1. Home **Settings gear → Appearance**.
2. Enable **AMOLED black**.
3. Use **Dark**, or **System** when the device is in dark mode.

Home and editor canvases become pure `#000000`. Note accents, cards, readable controls and subtly raised panels remain. Light mode retains its appearance; the AMOLED preference stays ready for the next dark phase. This device preference persists across restarts, independently of note data and Google accounts.

## Install

Open [Nexa Notes 1.0.24](../releases/Nexa-Notes-1.0.24-Android.apk) on an arm64 Android 7.0+ phone and choose **Update**. Keep the existing app installed to retain local notes. No Firebase project changes, CLI access, new permissions, dependency upgrades or code edits are required.


## Reviewed renders

[Dark label picker](visual-qa/1.0.24-labels-picker-dark.png) · [Light label picker](visual-qa/1.0.24-labels-picker-light.png) · [Bulk labels](visual-qa/1.0.24-labels-bulk.png) · [AMOLED settings](visual-qa/1.0.24-settings-amoled.png) · [AMOLED home](visual-qa/1.0.24-home-amoled.png) · [AMOLED editor](visual-qa/1.0.24-editor-amoled.png) · [Opening dark](visual-qa/1.0.24-note-opening-dark.png) · [Opening light](visual-qa/1.0.24-note-opening-light.png) · [Opening AMOLED](visual-qa/1.0.24-note-opening-amoled.png).
