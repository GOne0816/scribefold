# Final visual consistency — unreleased, 7 November 2026

The original Violet/Cyan/Pink/Amber/Blue palette, dark default, light/system choices and reference-inspired writing layout remain. This pass aligns the existing screens and their interaction states; it does not build or install an APK.

[Dark overview](visual-qa/consistency-dark.png) · [Light overview](visual-qa/consistency-light.png)

## What changed

- **Surfaces:** explicit cool canvas/container/modal layers replace neutral grey fallbacks in sheets, dialogs, menus and code surfaces. Note-specific component themes inherit the note accent. App bars and bottom navigation use predictable fills without extra Material tint overlays.
- **Typography:** Space Grotesk consistently covers UI, headings, buttons and menus; Roboto covers writing and history content; JetBrains Mono covers code. Component text themes include the font explicitly, rather than relying on a fallback. Shared UI roles cover 12 px captions, 14 px sections, 16 px rows and 22 px sheet headings; the large document title remains.
- **Geometry:** home, settings and history share a 24 px gutter. Panels use 24 px corners, structured blocks 20 px and sheets 28 px. Shared rail buttons retain 48 px hit areas with 20 px icons; their fixed +/back controls and horizontal scrolling remain. Document line spacing, custom gaps and caret/keyboard layout calculations are preserved.
- **Pills and feedback:** the editor toolbar, home selection rail and drag-delete target share tinted fill, outline, selected-state grammar and a softer shadow. Destructive actions use the semantic error color. The creation button and dragged block preview no longer have heavy black elevation shadows. Toast expiry and Undo behaviour remain covered by existing tests.
- **Settings:** shared header/Close control, Workspace/Appearance/Your data sections, grouped tonal panels, readable account/error text, wrapping theme choices and a clear export action. Account buttons disable during busy operations. The footer no longer displays the stale hard-coded “1.0” label.
- **Dialogs and menus:** uniform corners, text hierarchy and action sizing; label/link fields opt into padded fills while document fields remain plain. Editor dialogs/history open from the note's themed scaffold so they use its accent.
- **History preview:** shared quote/code/callout frames, matching document fonts, heading sizes, indentation and checklist treatment. The one required Quill terminal newline is excluded from display, eliminating an extra blank paragraph. Intentional additional newlines and saved gaps remain; note/revision JSON is untouched.
- **Onboarding:** the same button/text roles and a readable 12 px recovery explanation in both appearances. Dark/Light/System behaviour and local-only/Google flows remain.

## Shared implementation

- `lib/app/theme.dart`: color roles, typography and component themes, rebuilt for each note accent.
- `lib/app/visuals.dart`: common geometry, panels, sheet headers, tool buttons, pill decoration and dialog input decoration.
- `lib/features/notes/presentation/structured_block_frame.dart`: presentation-only frames reused by editing and history preview.

Stored note colors, data/schema, account/cache boundaries, Firebase rules/configuration, editor commands, hold timing and autosave/sync remain compatible. No new dependency, native source change or package-version bump was required. Toolbar customization/privacy-lock features were not added in this visual pass.

## Validation

- Final `flutter analyze --no-pub`: no issues.
- Final `flutter test --no-pub`: **130 tests passed** against the reviewed screenshots without regenerating baselines in the final run.
- Existing tests continue to cover caret visibility/keyboard geometry, IME Backspace, hold reorder/delete/Undo, pill clipping, nested numbering/gaps, home/Trash selection, search, share/import, history restore and save/sync error recovery.
- Seven new checks include a contrast test across all five note accents in dark/light mode and six widget cases covering settings theme switching/closing/export, note-accent menus/dialogs, account-error Retry and sign-out confirmation at 150% text, plus System/onboarding on a narrow display.
- Contrast checks require at least **4.5:1** for theme body/metadata foregrounds against the tested surface layers and primary-button foreground/background pairs. Existing code-block tests retain their stronger contrast checks.
- Nine new captures cover settings (dark/light/account error), note menus (dark/light), label dialogs (dark/light), and onboarding (dark/light). All **40** golden states were reviewed in contact sheets, with core screens also checked at full resolution. Golden changes are intentional for this visual pass.
- [Review sheet 1](visual-qa/review-1.jpg), [2](visual-qa/review-2.jpg), [3](visual-qa/review-3.jpg), [4](visual-qa/review-4.jpg). These contain disposable fixture content, not personal notes.
- No Firebase CLI/Console mutation, production-data access, billing change or APK build/install/upload. Existing arm64 APK remains **1.0.8+9**, SHA-256 `9ee3473df9bd75a9bfd02d42570d13f3a3eeea13f930cdf11f3164c88d4dc83b`. Native/rules tests were not rerun because their source was unchanged.

## Manual setup

**None.** No code edits, Firebase steps, signing keys, migration or configuration changes are required. The installed 1.0.8 app needs a future requested update before it will show these changes.

After that update, check the real phone's dark/light/system rendering, font size/display scale, note-colored menus, scrolling settings sheet, code contrast, keyboard animations, edge-to-edge system bars, and hold-drag/delete/Undo using a disposable note. Automated Flutter screenshots use simulated insets and do not establish real OS-keyboard behaviour. The earlier installed-1.0.8 drag-delete observation and pending two-device/reinstall checks remain in `RELIABILITY_QA.md`.
