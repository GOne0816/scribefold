# Checkbox spacing and clearer block styling — 1.0.22

For the subsequent Enter/link refinements, muted home-card code and plain Callout icon, see [1.0.23](ENTER_AND_LINKS.md).

- **Checkboxes:** keep the larger 22 px circles, add 3 px above and below each editor row, and use an 8 px gap between the circle and its text. These dimensions scale with text size. The same geometry is used in history and proportionally in home previews; automatic card heights include the extra space. Nested continuation text follows the updated text column. Deliberate user spacing remains additive.
- **Highlight:** a rounded accent marker tint, with stronger separation from the paper. It follows the note accent and theme.
- **Inline code:** monospace accent text on a darker/neutral inset surface with a fine rounded outline. It is distinct from the filled highlight marker in editor, home previews and history. Combining code with highlight retains the marker fill and the code outline/monospace. No backticks, icons or hidden characters are added to saved text.
- **Bullets:** slightly larger solid circular markers, centered against the first text line, with a consistent gap before the content. Nested bullets and enlarged text use the same shared layout.
- **Callout:** a compact gradient-tinted panel, soft border and small tonal lightbulb badge. The content remains first, without a header row. Existing multiline editing and optional whole-block copy remain available; Settings → Editor controls the copy icon.

Install the [1.0.22 APK](../releases/Nexa-Notes-1.0.22-Android.apk) as an **Update**, without uninstalling. No Firebase setup, rules publication, code changes or additional permissions are needed. Existing note content and storage format are preserved. Physical phone checks remain necessary for keyboard/gesture feel after updating.


## Reviewed renders

[Dark editor](visual-qa/1.0.22-writing-rhythm-dark.png) · [Light editor](visual-qa/1.0.22-writing-rhythm-light.png) · [Narrow/150% dark](visual-qa/1.0.22-writing-rhythm-dark-large.png) · [Narrow/150% light](visual-qa/1.0.22-writing-rhythm-light-large.png) · [Dark home](visual-qa/1.0.22-home.png) · [Light home](visual-qa/1.0.22-home-light.png) · [Dark history](visual-qa/1.0.22-history-preview-dark.png) · [Light history](visual-qa/1.0.22-history-preview-light.png).
