# Editor details and actions — 1.0.17

## Login alignment

Expanded login fields use one fixed icon gutter and centered text lines. The platform, account and password share the same text column, also matching the collapsed summary. Field icons and text centers stay aligned at narrow widths and larger system font sizes.

## Tools in order

The main pill starts with Text formatting, Add child, Indent/Outdent, Move up/down, then More/Less spacing. The + stays fixed at the left; Finish editing stays fixed at the right of the main pill, so hiding the keyboard never requires scrolling. The icon rail still scrolls, with soft clipping at its edges.

The + submenu starts with Text, New line, Checklist, Bullet list, Numbered list and Login details; headings, Code, Quote, Callout and Divider follow. Formatting starts with Bold, Italic, Underline and Link; Highlight, Inline code and Strike follow. Existing link formatting lights up the Link action. Home selection prioritizes Pin, Archive and Trash, followed by Accent and Resize. All icons retain tooltips and accessibility names.

## Copy and checkbox controls

Quote and ordinary Callout have small whole-block copy icons, preserving actual line breaks and trailing spaces. Legacy credential Callouts keep the ID/password icons as well; their whole-block copy is marked sensitive on Android too. Feedback stays inside its icon for two seconds and copying does not change editor selection or note data. Editor and read-only history use the same frames.

Checkboxes have a rounded square outline, accent fill and tick, a subtle row border, and muted/struck completed text. The same checkmark appears in home cards and history. Completion does not change the block text, and Undo restores the previous state. The control is centered against the first text line, including larger text.

## Links

1. Select words, then Text formatting → Link. Or place the caret where a new link should go.
2. The form has Text to display and Website or email. A bare domain gains https://; a bare email gains mailto:. If Text to display is empty, the address is inserted as its text.
3. Save link applies to the captured range or inserts at the caret. Invalid values remain in the form with an inline error. Cancel restores the previous selection without changing the note.
4. Place the caret within an existing link, then open Link to edit the entire link, including adjacent styled fragments. Copy link, Open link and Remove link are available. Remove preserves the words; changing just the URL preserves their rich formatting.
5. Insertion and formatting are one Undo step. Later typing outside the link remains unlinked. Links use the note's accent and underline. Existing Quill link gestures also launch through the same URL validation and external-app handling.

Only http, https and mailto destinations are accepted. Opening failure is reported without changing the saved link. A form cannot apply to a disposed/replaced block or a different signed-in account. URL launcher 6.3.3 was already resolved transitively; it is now declared directly, with no version upgrade or new native permission.

## Install and verify

Install 1.0.17 as an Update over the existing app; keep the installation to preserve local notes. No Firebase setting, rules deployment, migration or code edit is needed. Check the new field alignment, copy icons, checkbox tap and link flow with the actual phone keyboard after updating. Automated results and artifact verification are recorded in VALIDATION.md.
