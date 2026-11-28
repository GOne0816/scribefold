# Short swipes, circular tasks and quieter tools — 1.0.20

Historical 1.0.20 guide. For current gesture locking, action alignment, larger circles, copy settings and colors, see [the 1.0.21 guide](GESTURE_SETTINGS.md).

## Hold, then swipe

Hold a reading block for about **650 ms**. Move **left to Copy**, **right to Delete**, or vertically to reorder. Copy/Delete no longer require reaching a bubble at a screen edge. A **72 logical-pixel** horizontal movement arms the action; the revealed accent strip shows the action and a checkmark, with a small haptic cue. Release to act. Return toward the starting point before releasing, or cancel the gesture, to cancel the action. A shorter swipe does nothing.

Direction locks after an intentional initial movement: a vertical reorder cannot turn into a deletion because the finger later drifts sideways. A horizontal swipe never reorders other blocks. Its vertical jitter is visually cancelled, and its content travel is capped. Physical left/right directions apply in either text direction.

A single tap still enters editing, where holding text uses native word selection. Finish editing or tap outside the text before using the block gesture. Copy includes the complete typed subtree. Open another note and tap **Paste block** in the main pill; Undo/Redo treats the paste as one action. Delete also includes children and has Undo. The private, account-scoped app-session clipboard is unchanged.

## Checkbox rows

The mark is circular and text-sized, with an ordinary word-space before the text. There is no checkbox row padding, margin, background or automatic vertical gap. Consecutive rows flow at the text line height. Nested continuation text aligns with the checklist's text column. The same circular mark and spacing are used in home previews and history; automatic card measurements use the new compact row dimensions. Existing deliberate block spacing is retained.

## Drag highlight and tools

The lifted block keeps its exact original width, line wraps and indentation. Highlight paint extends just beyond its bounds to contain leading glyphs; clipped swipe content stays inside the revealed strip. Quill selection and text offsets are unchanged.

The main pill fits **+**, **Text formatting**, **Paste block** (when available), **Block actions** and **Finish editing**, with a compact centered width. The + submenu holds types/newline; Formatting holds inline styles/link. Block actions puts Move up/down first, then Add child, Indent/Outdent, Copy and spacing. Submenus remain in the pill, use the double-back arrow and scroll horizontally without replacing the keyboard. Every icon has a tooltip and accessibility name.

## Install and check

1. Open `releases/Nexa-Notes-1.0.20-Android.apk` on your arm64 Android 7.0+ phone.
2. Choose **Update** over the existing app; do not uninstall.
3. Try short left/right swipes, a vertical reorder, circular tasks and the Block actions submenu with your usual keyboard.

No code editing, Firebase configuration, rules deployment or new native permission is required. Actual phone gesture/keyboard verification remains necessary after updating; automated widget renders simulate Android gestures and keyboard insets.

## Reviewed renders

[Copy swipe](visual-qa/swipe-copy.png) · [Delete swipe](visual-qa/swipe-delete.png) · [Dark tasks/tools](visual-qa/tasks-tools-dark.png) · [Light tasks/tools](visual-qa/tasks-tools-light.png) · [Nested drag alignment](visual-qa/drag-alignment-dark.png).
