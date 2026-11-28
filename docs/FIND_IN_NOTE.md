# Find inside a note — Android 1.0.27

Included in [Nexa Notes 1.0.27](../releases/Nexa-Notes-1.0.27-Android.apk), alongside Table blocks and the image viewer. Install as Update without uninstalling.

## Use it

1. Open a note → **… → Find in note**. With a physical keyboard, Ctrl+F or Cmd+F opens the same search, including from a rich-text cell.
2. Type a word or phrase. Matching text gets a temporary theme-colored highlight; the current match has a stronger fill/outline. The top bar shows the current result/count, with Previous/Next arrows. Search replaces the normal app bar and hides the editing pill while open.
3. Use the arrows or the keyboard Search action to move between results. Navigation wraps at the first/last result. Shift+Enter moves backward. The selected match is revealed inside long text, off-screen lazy blocks and horizontally scrolled table cells without moving focus away from the search input.
4. Clear resets the query. Close, Escape or navigation Back closes find before leaving the note. Close find to resume editing and block actions at the current document position.

Search treats the input as a literal phrase, with case, typographic quotes/dashes and repeated whitespace normalized like Home search. It uses substring matches, so `idea` also matches `ideas`. Original Unicode UTF-16 ranges preserve emoji, Hindi and rich-text offsets. Phrases stay within an individual title, block or table cell.

Title, ordinary text/headings/lists, Code, Quote, Callout and every table cell are included. Login Details searches its platform/site and account/ID fields. Passwords, image placeholders, empty-cell hints and formatting labels are excluded. Home search and the existing compact Find login/copy sheet remain available.

Queries and highlights stay in memory on this device. Searching does not modify the title/body, stored formatting, timestamps, Undo history, local notes or cloud data. The search input retains native selection, and selecting query text does not restart search or reset the current result.

## Behavior and limits

Matching is debounced by 120 ms. Up to 1000 matches are indexed and painted; a `+` count explicitly indicates more results. This bounds decoration/navigation work without truncating stored content. Only mounted rich-text editors render highlights. Lazy result navigation uses index estimates corrected by actual laid-out block positions, and jumps use the existing reduced-motion preference.

A table result scrolls the table horizontally and reveals the matching text vertically. It does not open a cell editor or take the keyboard from search. Login results remain in compact metadata summaries, with wrapping during find so longer IDs can be read without revealing a password. Closing/canceling a query invalidates pending navigation work.

No Firebase setup, rule publication, native code, new dependency or Android permission is required. There are no manual app code edits. Install the 1.0.27 APK as Update, or use the existing Flutter development setup. [Table compatibility guide](TABLE_BLOCKS.md).

## Validation

Focused tests cover literal/Unicode ranges, document-order results, metadata privacy, bounded counts, navigation through title/formatting/code/table/login, unchanged saved note JSON and Undo, 250-block lazy seeking and a match after 160 code lines, a far table column at 320 px/150% text, Ctrl+F/Escape/system Back, query-selection stability and cancellation. Dark/light snapshots are reviewed at full size. Final whole-suite and analysis results are recorded in [VALIDATION.md](VALIDATION.md).

These are automated source/widget checks. Physical-phone keyboard interactions and real-device profiling were not performed in this turn.

![Dark find toolbar and matches](visual-qa/find-note-dark.png)
![Light find toolbar and matches](visual-qa/find-note-light.png)
