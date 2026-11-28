# Editor pill usability — 1.0.46

Included with the Home, Account & Settings and Help update in **1.0.46 / Android2047**, built, verified and wirelessly installed in place.

## Placement and navigation

- The main pill keeps a stable width and common-tool order: **+**, **Text formatting**, **Block actions**, **Copy and paste**, then the fixed keyboard-hide control. On phones it stays within the screen; on larger displays its width is capped at 420 logical pixels.
- Selecting a table adds one highlighted **Table tools** shortcut immediately before keyboard-hide, outside the scrolling rail. It does not insert an icon before the common tools. On narrow screens the common rail can scroll; the table shortcut and + stay reachable.
- All tool buttons remain icon-only with named tooltips and 48 px targets. + contains block types and templates. Double-back returns to the parent group.
- Long groups have a thin themed horizontal scroll thumb and soft edge fading. The fixed controls remain outside the clipping/fade. Compact submenus keep their existing size and reduced-motion behavior.

## Table tools

The first group offers **Next cell**, **Previous cell**, **Add row below**, **Add column right**, **Table calculations**, **Cell alignment**, and **Table structure**, in that order.

**Cell alignment** contains Left / Center / Right. **Table structure** contains Header row, Add row above, Add column left, Remove row and Remove column. Removal controls use the theme's error color. Unavailable actions explain whether a cell must be selected or a dimension limit has been reached, including the minimum one-row/one-column limits.

Returning from either subgroup goes to Table tools; returning again goes to the main pill. Selecting ordinary text while a table subgroup is visible shows the common tools instead. Menu navigation preserves the live table editor, text selection and keyboard. Ordinary text still edits directly on tap.

## Verification

Seven new regression tests cover stable common-tool coordinates, contextual shortcut reachability at 320 px, nested navigation, selected-cell formatting, caret-at-end on Next, retained keyboard, safe minimum-dimension explanations and switching back to text. Four new dark/light captures cover the table root and structure group. Existing table, split/merge and keyboard tests exercise the same commands through their new groups.

**484 Flutter tests / 129 goldens pass without regenerating baselines in the final run; analysis clean.** The focused editor/table/keyboard run passed 57 tests. Of 125 existing screenshots, 54 remain identical; 69 changes stay within toolbar bands and two reflect the new guide text. Four new captures and the changed regions were reviewed. Full results are recorded in [VALIDATION.md](VALIDATION.md). Physical Samsung HoneyBoard/Hinglish checks additionally passed five Next actions, six content/visibility checkpoints, both table submenus and app-restart persistence. No new frame-rate benchmark was run. [Device report](device-qa/2026-11-10/usability-1.0.46.json).

**Manual setup: none.** No Firebase, native code, dependencies, permissions, schema, encryption or stored note data changes. Installed in place as 1.0.46; existing data identity and Google sign-in were retained.

## Previews

[Dark main pill](visual-qa/pill-table-root-dark.png) · [Light main pill](visual-qa/pill-table-root-light.png) · [Dark table structure](visual-qa/pill-table-structure-dark.png) · [Light table structure](visual-qa/pill-table-structure-light.png).
