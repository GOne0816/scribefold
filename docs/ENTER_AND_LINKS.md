# Consistent Enter and quieter inline details — 1.0.23

For the next label-assignment, transition-color and AMOLED additions, see [1.0.24](LABELS_AND_AMOLED.md).

## Text and headings

Text and Heading 1/2/3 now use the same multiline Enter behavior as Code, Quote and Callout:

1. Press **Enter** to add a line inside the current block.
2. On its **final blank line**, press Enter again to exit into a new Text block after its children.

Earlier blank lines, indentation and inline formatting remain intact. An empty heading converts to Text in place. An initially empty Text block accepts a blank line; another Enter creates a new Text block. Lists/checklists still continue their type and numbering with one Enter, and an empty list item exits/outdents as before.

The redundant **+ → New line in block** command was removed in 1.0.39; Enter already inserts a line. **Shift+Enter** on a hardware keyboard preserves deliberate blank lines without the double-Enter exit. **+ → Text** still immediately inserts a plain block after a filled block and its children. Undo/Redo covers the exit as one operation.

## Link arrow at the end

The small open-in-browser arrow follows the linked words. Adjacent bold/italic fragments with the same URL share one arrow at the end of the full link. Link text remains selectable; tap the arrow to open the destination without moving selection or dismissing the keyboard. The same trailing placement is used in history and noninteractive home previews.

Arrows remain presentation-only. Copy, persisted note JSON and caret positions use source text. The editor's IME composition splitter now explicitly excludes presentation controls when dividing a composing run.

## Softer home code and a plain Callout icon

On home cards, inline code uses neutral text with a faint surface and subtle outline, avoiding a bright code chip against a tinted card. The editor/history retain the existing outlined monospace accent style. All nine note colors and both themes are supported.

Callout keeps its existing compact gradient panel and optional copy action. The lightbulb is plain, without the badge background.

## Update

Install [Nexa Notes 1.0.23](../releases/Nexa-Notes-1.0.23-Android.apk) as an **Update** over the installed app; do not uninstall. No Firebase setup, rules publication, code edits, dependency upgrade or new Android permissions are required. Physical phone keyboard/browser/gesture verification remains pending.


## Reviewed renders

[Dark editor](visual-qa/1.0.23-writing-rhythm-dark.png) · [Light editor](visual-qa/1.0.23-writing-rhythm-light.png) · [Narrow/150% dark](visual-qa/1.0.23-writing-rhythm-dark-large.png) · [Narrow/150% light](visual-qa/1.0.23-writing-rhythm-light-large.png) · [Dark home code](visual-qa/1.0.23-writing-home-dark.png) · [Light home code](visual-qa/1.0.23-writing-home-light.png) · [Dark history](visual-qa/1.0.23-history-preview-dark.png) · [Light history](visual-qa/1.0.23-history-preview-light.png).
