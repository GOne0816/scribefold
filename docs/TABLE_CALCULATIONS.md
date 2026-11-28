# Table calculations and Locked notes — 1.0.44

## Calculate a table

Tap any editable table cell, then choose **pill → Table tools → Table calculations**. The existing main pill groups stay the same; calculations have one entry inside Table tools.

- Choose **Total** or **Average** beside an input or calculated column. A compact footer shows the live result, number count and non-numeric entries ignored. Its small copy icon copies only the displayed result.
- Choose **Multiply columns**, then select two input columns (for example Quantity and Price). **Add Amount column** appends a new calculated column without replacing existing data. Apply the panel; the table reveals the appended column horizontally.
- Rename the Amount header like any normal heading cell. Calculated body cells are read-only and show a subtle function icon. Changing either input updates the row and its footer automatically. Keyboard Next/Previous skips calculated body cells while retaining the existing editor/input connection.
- Reopen the panel to edit a multiplication's source columns using its pencil. The text icon **Keep results as text** converts valid results into ordinary editable values and detaches future updates. It is disabled while a calculation has errors. Standard table row/column controls remain available.
- **No summary** removes a column footer. Cancel leaves the saved table unchanged. Applying panel settings is one Undo step; regular input edits retain ordinary autosave/Undo.

Headers and blanks are excluded from summaries. Nonnumeric text is ignored with an explicit count. Inputs accept signed decimals and valid western/Indian comma grouping, such as `1,250.5` or `1,00,000`. Use numeric values without currency symbols, percentages, identifiers or free-form expressions; those remain text. Each numeric input is bounded to 128 characters. Existing 50-row/12-column table limits remain.

Arithmetic uses exact decimal source fractions and rounds only displayed results to 12 decimal places, matching Calculation blocks. Totals do not sum already-rounded row displays. A source error, removed input column or oversized result prevents a misleading partial computed total. Deleted source columns retain explicit missing-reference errors; inserting/reordering positions cannot silently retarget a formula. Choose replacement source columns to repair it. Computed columns cannot be inputs to other computed columns, avoiding recursive dependencies.

Calculations work offline and travel with the existing note JSON, Google sync, version history, private block clipboard and encryption. Copies use the same formula configuration inside their own independent table. Templates retain formulas/summary choices while clearing table body inputs. Find supports visible calculated body values. Text sharing and Markdown export include calculated values and footer summaries. Home keeps its bounded 3×3 table preview; calculations cache within each immutable table rather than rerunning continuously during scrolling.

Existing tables omit calculation metadata and keep their original history checksums. No migration or Firebase setup is needed. Other devices should use 1.0.44 or newer before editing calculated tables, so older clients do not discard the new optional settings.

## Locked section

Home's bottom navigation is **Notes / Locked / Archive / Trash**. Locked collects all encrypted notes that are not in Trash, including archived ones. Existing Notes/Archive views still show their original locked placeholders. Selecting **Locked** clears the current search/filter and displays only safe locked placeholders, pin state and ordinary layout metadata. Note content remains encrypted; opening a card uses the existing fingerprint-first/master PIN unlock flow.

There is no separate folder password, duplicate note copy or automatic bulk unlock. Create/lock notes through the existing normal Notes flow and multi-selection lock action. The Locked section has no plaintext-new-note button. Its selection tools support pinning, archive/unarchive, Trash, accent and size; redundant Lock/label controls are hidden. A mixed archive selection archives all selected notes; an entirely archived selection offers Unarchive. Deleted protected notes remain in Trash until restored or purged under the existing rules.

No new account, native permission, Firebase collection/rule, master lock/recovery setting or manual console step is required. This update is installed over the existing app, preserving its app data.
