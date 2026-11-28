# Locked card names and minimal calculations — 1.0.47

Released and wirelessly installed in place as **1.0.47 / Android2048** on Samsung SM-S711B. Existing app UID and original installation date retained; startup error checks passed.

## Find a locked note

The note's **title/name** is used as its visible card label. A compact lock icon and “Tap to unlock” remain below it. Locked cards can now be searched by that name in the Locked tab; archived protected notes remain included.

This card name is intentionally visible before unlocking and syncs as owner-only Firebase metadata. Body text, tags, credentials, images and history remain encrypted. Search uses only the visible name, never those private fields. Card names use up to 120 UTF-16 units, preserving surrogate pairs and collapsing line breaks. The original full title remains intact inside the encrypted body.

- New locks made from Home or the editor include their card name immediately.
- Existing notes with no visible name gain one after their **next successful unlock**. No extra PIN prompt or naming dialog is added. Publishing this metadata keeps the existing ciphertext unchanged; it does not decrypt all notes in the background.
- Renaming an opened note updates the visible name on autosave. Repeated unlocks with an unchanged name create no extra metadata write.
- Restoring a note on another current-version device retains its visible name. Older app builds can drop this optional label when rewriting an encrypted record; they retain the encrypted content. Update other devices when the new release is available.

The optional name is stored inside the existing encrypted-envelope map, omitted for older unnamed envelopes. Existing note/history byte formats without that field retain their checksums. Salt, key wrapping, master PIN/fingerprint, recovery and AES-GCM payload/AAD are unchanged. Publishing from closed, account-switched or stale-payload sessions is guarded. Private labels/task counts/previews are also excluded from locked-card rendering and search.

## Calculation block

- A short expression and its live result share one compact row. Longer expressions/results wrap naturally.
- Softer 14 px corners, a very light tint and a thin border replace the heavier panel. There is no extra heading or duplicate example row.
- Empty blocks show **Calculate…** and a small help icon. Invalid expressions show a short quiet explanation; valid results have a compact **Copy result** button that copies only the value.
- The equals sign follows the first result line, including large numbers and accessibility text sizes. Enter still exits this block; arithmetic semantics and 12-place division rounding are unchanged.
- The editable child keeps the same element and input connection when layout changes between inline/wrapped/empty/error states. Copying preserves selection; there is no typing-height animation.

## Validation and setup

Seven new tests cover named-envelope local/cloud round trips, restart and title editing, private-field exclusion, unchanged legacy ciphertext, stale-payload protection, Locked search without unlocking, and compact-calculation selection/keyboard/copy/empty/error/large-text behavior. Existing PIN/fingerprint cancellation, wrong PIN, recovery, background relock and bulk-lock checks retain their protection assertions while expecting visible names.

**491 Flutter tests / 133 goldens pass without baseline regeneration; analysis clean. 27 local demo rules tests pass.** Dark/light named-card and calculator captures, including 320 px / 1.3× text, were reviewed: five existing captures changed, four were added, and 124 remain identical. See [VALIDATION.md](VALIDATION.md) for final counts and logs. Local demo-emulator checks verify that current owner-only rules accept the optional card name; the production database and rules were not accessed or changed.

**Manual Firebase/configuration steps: none.** No new permission, dependency, native code or key reset. Old notes only need their ordinary next unlock to populate the name. The requested update was installed without uninstalling or clearing data. Fresh PIN/fingerprint/recovery and physical frame-rate checks were not performed; private note contents were not inspected. Older locked notes acquire their visible name after the user next unlocks them normally.

## Previews

[Locked dark](visual-qa/names-minimal-locked-folder-dark.png) · [Locked light](visual-qa/names-minimal-locked-folder-light.png) · [Narrow Locked dark](visual-qa/names-minimal-locked-names-small-dark.png) · [Narrow Locked light](visual-qa/names-minimal-locked-names-small-light.png).

[Calculation dark](visual-qa/names-minimal-calculation-dark.png) · [Calculation light](visual-qa/names-minimal-calculation-light.png) · [Calculation edge states dark](visual-qa/names-minimal-calculation-compact-dark.png) · [Calculation edge states light](visual-qa/names-minimal-calculation-compact-light.png).
