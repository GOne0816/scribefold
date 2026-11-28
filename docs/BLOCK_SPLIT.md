# Split a block — 1.0.38

1. Tap inside a Text, Heading, Quote, Callout, Code or list block.
2. Place the cursor where you want the two parts to separate.
3. Open the pill's **Block actions** (sliders) and tap **Split block at cursor** (branching arrows), beside Merge.

Both parts keep the original block type, indentation, checklist state and inline formatting. The first keeps its ID; the second receives a new ID and the cursor moves to its beginning. Autosave runs normally. **One Undo** restores the original block; Redo restores the same two parts.

An existing newline at the cursor is reused as the boundary, so splitting a multiline Code/Quote/Callout does not add an unwanted blank line. Other deliberate blank lines and spaces stay intact. A parent's children remain under the first half; the second half follows its subtree, and numbered siblings update normally. For a plain block, its trailing spacing moves to the second half.

The button is disabled at the beginning/end, while a text range is selected, or for images, tables, login details, Details fields and dividers. Place a single cursor inside the block first. Enter's existing multiline/double-Enter behavior is unchanged.

No Firebase setup, config/rule/schema change, permission or data migration is required. Existing Gallery/Google Photos choices, Merge, locks and Home/note motion are retained.
