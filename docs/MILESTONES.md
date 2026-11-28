# Nexa Notes milestones

## M1 — UI and durable local notes
Implemented app shell, dark/light theme foundations, note model, Riverpod controller, atomic local JSON storage and persisted outbox. Run `flutter run` from the project root. Tap +, type, leave the editor, and restart to verify persistence.

Manual setup: none. Firebase, Google accounts, SHA fingerprints, and google-services.json are not needed for local mode. Android SDK and Flutter must be installed; this workspace has both.

## M2 — Block editor
Implemented Quill rich text inside portable blocks: slash menu, heading levels, bullets, numbering, checklist, quote, code, divider, callout, Markdown shortcuts, split on Enter, drag grips, per-block options, inline formatting/link toolbar, note-level undo/redo, title, labels, tile size, pinning, and immediate local autosave.

Manual setup: none. Run `flutter run`, create a note, type `/`, choose a block, select text to format it using the toolbar, and drag a block by its grip. Labels accept comma-separated values. Firebase configuration is still optional and not needed for this milestone.

## M3 — Bento grid, search, labels and lifecycle
Implemented responsive staggered tiles (auto/small/wide/tall/large), formatted previews, checklist progress, accent palettes, pinned section, title/body/label search, label chips, long-press selection, bulk pin/color/archive/trash, archive restore, Trash restore and permanent deletion, persistent theme choice, and Markdown export through Android's share sheet. Per-note sizing and labels are in the editor's menu.

Manual setup: none. `flutter run` builds the local app. Long-press a card to select; tap additional cards; use the action row. Open Archive or Trash in the bottom navigation. Tap a trashed note to restore/delete it. Use Settings → Export to share/save Markdown through an installed destination app. No storage permission is required.

## M4 — Google authentication and Firestore sync
Implemented optional native Firebase initialization, first-run Google/skip flow, later sign-in, Google Sign-In v7, account-scoped caches, guest-note migration, Firestore persistence, metadata-aware status, a durable offline outbox, transactional timestamp conflict handling, retries, sign-out, and synced archive/Trash/tombstones. Added owner-only Firestore rules and an optional daily Trash cleanup function.

Workspace setup completed through Firebase Console: project `YOUR_FIREBASE_PROJECT_ID`, Android registration, SHA-1/SHA-256, Google provider, refreshed Android configuration, Standard Firestore in Mumbai, and published owner-only rules. No Firebase CLI access was granted. A configured rebuild is required for native settings to take effect.

Manual checks remaining: **FIREBASE_SETUP.md section 6** covers device Google sign-in, offline/reconnect, and uninstall/reinstall restoration. For a different machine/project, follow sections 1–4. Section 5's optional scheduled cleanup requires Blaze billing and has not been deployed; the current project stays on Spark.

## M5 — Polish, accessibility and delivery
Implemented neon glass-style gradient cards, soft border/glow accents, hero/fade editor transitions, staggered grid entrance, haptics, rounded controls, custom Android branding/splash, bundled offline fonts, immediate body focus for capture, and dark/light/system appearance. Extracted card/block/toolbar/settings widgets and formatted the Dart source. Added persistence, sync edge-case, interaction, visual, and Firestore emulator rule checks.

Manual setup: none for local use. Run `flutter run` or build/install an APK with `flutter build apk --debug`. Google sync still needs M4's setup. For a Play Store release, configure your own Android signing key and register its SHA fingerprints; the provided APKs are signed with the development key. The optional home-screen widget is deferred.

## 1.0.1 — Continuous document layout

Removed per-paragraph vertical padding, fixed minimum editor heights, and always-visible row controls. Body text uses compact 1.35 line height, full-width text alignment, and bundled Roboto regular/bold/italic fonts. Heading spacing is deliberate; lists stay compact, while code/callout styling remains distinct. Paragraph style and removal are available in the bottom toolbar. Reorder grips appear only in **editor menu → Reorder blocks**. Tap the blank document area to continue writing.

Manual setup: install the new 1.0.1 APK over the existing app. Keep the app installed during the update to retain local notes. Firebase configuration and the note data format are unchanged; no migration or Firebase Console changes are required.

## 1.0.2 — Editor and home interaction polish

Six-dot long-press grips are available directly in the writing view; the document uses a single scrolling sliver list so dragging near an edge scrolls long notes. Small paragraph gaps and aligned title/body text add breathing room. Android soft-keyboard boundary deletion removes empty blocks or merges paragraphs while retaining rich text. Empty list items exit on Enter; Undo can restore merged/deleted paragraphs. An editor-only boundary character is stripped from every persisted delta and never enters search, export, or cloud sync.

The bottom bar groups paragraph style, Bold/Italic, insertion, and More formatting; less-used options are labelled in a sheet. Home cards measure content in Auto mode and expose a direct resize menu. Long-press opens a selection action popup with Select more and a floating action count; selecting notes does not insert a row above the grid or shift card content. Search can be cleared directly, cards use cleaner previews, and large text gets a responsive single-column layout.

Manual setup: install **1.0.2** over the existing app, without uninstalling. No Firebase changes, data migration, or code editing is needed. On your phone, try hold-and-drag, Backspace on an empty paragraph, a home-card resize, and Select more in the long-press popup. Device installation/visual checks remain user steps; automated gesture, IME, persistence, and layout checks are recorded in VALIDATION.md.

## 1.0.3 — Pastel paper design and keyboard visibility

Updated the app to follow the supplied visual reference: oversized My Notes heading, outlined filter pills, solid pastel cards with sculpted corners, checklist rows, circular capture button, and a warm paper editor with a large title and floating rounded formatting bar. Home retains Dark/Light/System; writing uses light paper in each mode. Existing color identifiers stay stable so old notes need no migration. Drag, Backspace merging, home resizing, and selection popups remain available.

The editor now observes keyboard/layout changes and scrolls the outer document to reveal the actual insertion caret above both the keyboard and formatting bar. This works within a long paragraph as well as between separate blocks. Regression checks simulate keyboard animation, typing, multiline paste, repeated Enter, landscape rotation, and long-title editing.

Manual setup: install **1.0.3** as an update over the existing app. Do not uninstall. No Firebase Console changes, data migration, or code editing are required. Physical phone verification remains: open a long note, type near the bottom, and confirm your phone's keyboard leaves the current line visible.

## 1.0.4 — Original cool palette with the reference's writing layout

Restored the violet/cyan/pink color family with deep blue-black dark surfaces and cool light surfaces. The new card shapes, oversized home heading, filters and resizing remain. The editor now follows Dark/Light/System instead of forcing warm paper. Stored color IDs and note data remain compatible.

Writing follows the reference: a large title, continuous body, rounded empty input box, and a compact icon menu below it. The menu moves above the keyboard during typing; the caret-reveal fix remains. Checklists use rounded rows. Normal writing has no drag dots or reserved gutter. Choose editor menu → Reorder blocks to reveal grips and block options, then Done to hide them again.

Manual setup: install **1.0.4** over the current app without uninstalling. No code edits, Firebase setup, or data migration are required. On the phone, verify keyboard visibility and the menu's switch between the document and keyboard positions.

## 1.0.5 — Direct manipulation, keyboard panels and nested writing

Inline code now uses explicit high-contrast foreground/background styles in both themes. The horizontal pill has distinct commands: + adds plain text, Aa changes block type, Bold/Italic format text, More contains the remaining inline options, and scrolling exposes Indent/Outdent/Add child/Finish editing. Type, slash and formatting choices use an in-layout keyboard replacement instead of floating over the document. Color/resize live only in the home's hold popup; the editor and card no longer duplicate them. Title metadata shows local creation/update date/time.

An unfocused block starts dragging after a 1.1-second hold; one tap places the caret and enables native text selection. Dismissing the keyboard exits editing for that block. A red drop target deletes the dragged block and its descendants, with Undo. No six-dot icons or reorder mode are needed. Parent move/delete and indentation preserve contiguous children.

Blocks have backward-compatible depth values (missing means zero, maximum six). Any block type can be nested. Numbering counts siblings and skips descendants. Enter keeps existing children with their parent and continues at the same depth; empty nested list items return to the parent's type/level. Markdown export preserves nesting.

Manual setup: install **1.0.5** over the existing app without uninstalling. Update other devices that edit these synced notes too: older app versions do not understand nesting depth. No code edits or Firebase Console/rules changes are needed. On the phone, check your keyboard's hide/show animation, hold-to-drag after leaving editing, red-target deletion/Undo, and a numbered item containing a child bullet and plain text.

## 1.0.6 — Pill submenus, stable document geometry and cleaner home

Removed the keyboard-area panels. Block type, Text formatting and Layout/spacing replace the contents of the same horizontal pill; a fixed double-left arrow returns to the main tools. All inline formatting lives in its submenu. The pill has a stronger tint, outline and shadow to separate it from code/checklists. Main tools include move up/down buttons that carry descendants.

The document keeps a full-height viewport as the keyboard opens/closes; only the floating pill changes position. Keyboard metrics alone do not scroll the text. Typing, caret selection or an explicit move may reveal a hidden caret. Plain text has no filled input box; empty text and heading blocks show simple placeholders. + inserts normal text after code/between blocks; double Enter at a code block's end exits to text. Per-block trailing gaps change in 12 px steps and persist/sync with Undo. The optional gapAfter field defaults to zero for old notes.

One metadata line shows Created until an edit, then Updated. Initial note persistence uses equal creation/update times. Home has a compact heading/count, persistent search, readable section labels, simpler cards without decorative grips, balanced Auto widths and a bottom-right capture button. The original cool palette remains.

Manual setup: update to **1.0.6** without uninstalling; update other synced devices before editing spacing/nesting there. No Firebase Console changes, code edits or data migration are required. On the phone, verify keyboard animations keep the text in place, try each pill submenu/back arrow, double Enter after code, More/Less spacing and move buttons.


## 1.0.7 — Icon rail and comfortable writing

The fixed circular + now opens all block-type icons. The type row also includes Add text block for inserting a paragraph after the current subtree. Inline formatting retains its submenu and fixed double-back control. All buttons are icons with tooltips/accessibility names. Indent, Outdent, Add child, More spacing and Less spacing are directly on the main row; the layout submenu and delete button are removed. Drag-to-delete remains available with Undo. The scrollable rail has padded, rounded, softly faded edges; +/back stays outside its clipping/mask.

The normal trailing writing area is half a screen, so the final line stops near mid-screen rather than the header. A saved gap on the final block takes effect when a following block exists, instead of extending the trailing scroll area. A line covered by the keyboard or toolbar is revealed near the phone midpoint. Short landscape/tall-keyboard layouts reserve only the extra space needed to reveal the line safely; that reserve persists when the keyboard closes to prevent a scroll jump. Already-visible lines remain still. Rotation recomputes geometry.

Quotes use a quiet accent rail and italic type. Code has an inset monospace surface, subtle header and border. Callouts use a tinted border/fill and a small lightbulb badge. Existing content, typing, nesting and drag interactions are preserved.

Manual setup: install **1.0.7** over the existing app without uninstalling. No Firebase setup or code edits are needed. On the phone, check + and back, swipe the pill both ways, try spacing on its main row, and type near the keyboard in portrait and landscape. Use the same Google account for the private APK link.


## 1.0.8 — Selection action pill, blank-note cleanup and faster editing

Home's capture button expands into a horizontal selection pill after a card is held. Holding no longer opens a modal. Tapping more cards keeps the pill available without changing grid geometry. Pin, color, resize, archive/unarchive and Trash are icons in the rail; color/size choices replace that rail with a fixed double-back arrow and persistent selection-count badge. Close or Android Back clears selection and restores +. The pill's height stays compact on narrow screens.

A note with no written title/body is moved to recoverable, synced Trash when its editor closes. Existing blank drafts are cleaned when home first opens. Whitespace, empty headings/code/checklists and dividers do not count as writing. Title-only, body-only and embedded content are retained. Drafts remain editable until leaving; owner checks prevent cleanup from crossing an account switch.

Reading blocks now drag after 650 ms. Tapping still enters editing and focused text keeps native word selection. The + submenu has one Text command with no default selected state: it inserts after a filled block (including code), or reuses/converts an empty block. Slash Text still converts its command block. Other block types retain their existing conversion behavior.

Formatting preserves a range while using the pill, allowing successive styles. Tapping the title, another block or blank page clears the old range. The toolbar shares the editor's text-field tap region so it does not dismiss its own selection. Collapse notifications suppress Quill keyboard/caret requests, preventing a dismissed block from stealing focus. A blank-page tap that dismisses a range does not also insert a paragraph.

Manual setup: install **1.0.8** over the existing app without uninstalling. No Firebase Console changes, code edits or data migration are needed. Use the same Google account for the private Drive download. On the phone, verify multi-selection with the pill open, 0.65-second hold-drag, the unified Text command, outside-tap selection dismissal and blank-note removal after Back. Empty notes can be restored from Trash within 30 days.


## Unreleased — improvement 1: reliability (no APK requested)

Started the improvement roadmap one item at a time. The home-screen widget is excluded. This pass fixes save-status accuracy, recovery of interrupted cloud watches, durable acknowledgement retries, snapshot shutdown/account-cache ordering, and a restored-note race during Trash cleanup. Automated tests cover real filesystem write failure and simulated two-device restore/convergence in addition to the existing Android editor interaction suite.

Wireless ADB baseline testing on the user's Samsung SM-S711B checked the existing 1.0.8 installation: typing/code visibility, stable keyboard-close geometry, hold-reorder/Undo, consecutive formatting/outside-tap dismissal, home selection/resize and online cold-restart retention. Drag-delete remains unresolved on the phone despite a passing new end-of-document deletion regression; the full suite now passes 66 tests. See `docs/RELIABILITY_QA.md` for evidence, limitations and remaining feature order. No APK was built or uploaded, no package version was changed, and no Firebase setup/deployment steps are required. The new source changes have not been installed or verified on a physical phone; offline, two-device and reinstall checks remain pending.

## Unreleased — editor notice, default Text and Trash selection

Before the next roadmap item, the requested five UI fixes are implemented in source. Block deletion uses a route-owned notice above the toolbar, with a three-second timer even when accessibility navigation is enabled. Undo remains in the app bar after expiry. Undo, a subsequent edit, a new drag, or leaving the editor clears the notice; notices never queue onto another screen. The editing toolbar and drag-delete target share one pill surface, spacing and 48 px circular icon. The preview disappears over an active delete target so it cannot cover the release hint.

Per the user's latest clarification, Text starts selected in Block types; a focused heading/list/code highlights its corresponding type. The single Text insert/reuse command still preserves filled code. Trash cards now enter multi-selection on tap or hold, with a compact Restore / Delete forever pill. Restoration preserves the archive state. Bulk permanent deletion confirms the count, supports Cancel, and writes the existing synced purge tombstones. Batch actions guard workspace changes and disable repeated submissions while saving. Home card body previews fade over their final 28 px; title, progress, labels and dates stay outside the fade.

Manual setup: none. No Firebase changes, code edits, data migration or APK build/install are needed for this source pass. These changes will reach the phone with a future requested build; they have not been installed in the existing 1.0.8 app. The roadmap widget remains excluded.

## Unreleased — improvement 2: Share to Nexa

Android text/link shares now enter a durable private inbox and become normal locally saved notes. The app preserves a supplied title, text/blank lines and standalone web links, then opens its usual editor. First launch waits for sign-in or local-only choice. Warm sharing preserves the editor underneath. Stable receipt/note IDs, disk-before-acknowledgement ordering and account claims prevent retry duplicates, overwritten drafts and imports into a changed workspace. Empty shared notes use recoverable cleanup on exit.

No new Dart/runtime dependency, device permission, note schema, Firebase rule/configuration or backend change was needed. Native Kotlin/manifest compilation and Robolectric tests run without APK packaging. Usage, implementation, references and physical-check limits are in `docs/SHARE_TO_NEXA.md`. Manual setup: none; the phone needs a future requested update before Android will offer the new share target. No APK was built or installed. Version history remains the next roadmap item; the widget remains skipped.


## Unreleased — improvement 3: Google-synced version history

A note's top-right … menu now contains Version history and Edit labels. Dated snapshots open read-only formatted previews with an explicit Restore button. Restore checkpoints current content first and keeps the live note's accent, size, pin/archive status and original creation time. Editor Undo remains usable. Session/cadence checkpoints, remote-winner protection and a 30-version retention policy avoid per-keystroke history noise.

A separate account-scoped atomic journal persists checkpoints before note replacements. Its durable upload/cleanup queues survive restart; cached/fetched history works offline. Sign-in migration includes guest history. Firestore stores immutable versions under each owner's note, with on-demand retrieval after reinstall/on another device. History failures remain visible while current notes keep syncing. Purged notes clear local versions and explicitly clean cloud subcollections on reconnect.

Validation: 105 Flutter tests and 9 Firestore emulator rules tests pass; analysis is clean. Dark/light history previews were reviewed. The matching owner-only rules were published via the authorized Firebase Console owner session on 7 November 2026. No CLI access, APK build/install/upload or paid service was used. The existing note schema and package version remain unchanged; crypto and intl are now explicit dependencies at their already-resolved versions.

Manual setup: **none for this configured workspace**; owner login and rules publication are complete. For another project, follow the exact Console steps in `docs/VERSION_HISTORY.md`. That document records cadence, 800 KB snapshot limit, client-driven cleanup, future-only history and the pending physical-phone/second-device/reinstall checks. Next requested roadmap item: better search; widget remains excluded.


## Unreleased — improvement 4: better local search

The existing search field now supports multi-word AND matching across title/current body/labels, in any order, plus quoted phrases and normalized whitespace/case/typography. Hindi, emoji and literal code punctuation remain meaningful. Exact/prefix titles receive relevance boosts; weighted title/label/body matches follow, with edit date and ID as stable tie breaks. An explicit result count identifies the current Notes/Archive/Trash scope; existing chips still narrow results.

Search cards display subtle palette-aware highlights and contextual excerpts beyond the usual first five blocks, including a matched later label. Auto sizing measures the excerpt; clearing search restores normal formatted previews and pinned-first sections. Query/filter changes clear hidden selections, bulk saves lock query editing, and account switches clear private search state/cache. Keyboard Search, page scrolling and opening a note dismiss the search keyboard.

Validation: 123 Flutter tests pass (11 new domain and 7 new widget cases); analysis is clean. Dark/light search screenshots were reviewed without regenerating older baselines. A 1,000-note synthetic workstation check exercised cached matching/excerpts; it does not establish phone frame rates. No dependency/schema/native/Firebase change, version bump or APK build/install/upload occurred.

Manual setup: **none**. `docs/SEARCH.md` explains matching, scope, ranking, limits and future physical checks. The installed 1.0.8 app needs a future requested update. Widget remains excluded; the next optional roadmap item is privacy lock, pending the user's next request.


## Unreleased — final visual consistency

Aligned cool surface roles, UI typography, sheet headers, panel corners, gutters, button states and tool rails across home, writing, search, selection, Trash, settings, menus, dialogs, history and onboarding. The existing palette and reference-style writing layout remain. Shared editor/history structured frames and explicit component fonts avoid style drift; themed editor dialogs inherit their note accent. Settings now groups Workspace, Appearance and Your data with a close control and wrapping accessible actions. Heavy creation/drag-preview elevation shadows are removed.

Validation: **130 Flutter tests passed**, analysis clean. Seven new contrast/widget checks supplement the existing keyboard, gesture, editor, search, share, history and sync regressions. All 40 golden states were visually reviewed, including nine new settings/menu/dialog/onboarding captures; the final test run compares the reviewed baselines normally. See `docs/VISUAL_CONSISTENCY.md` and the dark/light overviews in `docs/visual-qa/`.

Manual setup: **none**. No dependency, native/schema/Firebase/signing/version change, migration or APK build/install/upload. This source has not been installed on the phone; real phone/system-keyboard verification awaits a future requested update. The widget remains excluded. This pass covers visual consistency; toolbar customization and optional privacy lock are separate future requests.


## Card preview adjustment — 7 November 2026

Removed the bottom opacity fade from note-card body previews at the user's request. Preview text stays at its original opacity and is clipped to the card body. Dark/light palettes, formatted block previews, search highlights, title/task/label/date areas and stored note content are unchanged. Replaced fade-specific visual baselines with crisp-preview captures.


## Refined overflow fade — 7 November 2026

The user clarified that the fade should be improved, not removed. Restored it with layout-based overflow detection: fitting content remains fully opaque, and clipped content fades only through the final 14 px (at most 20% for very short previews). The eased transition keeps most text clear. Child layout measures rich text, checklist padding and text scaling directly; no scroll-controller state or delayed opacity update is needed. Metadata and titles remain outside the effect. Pixel checks cover the narrow transition, fitting content after overflow disappears, and very short viewports.


## Wider fade — 7 November 2026

At the user's request, increased the overflow fade to **48 px**. Replaced the narrow eased end with a smoothstep alpha curve across the entire blend, smoothly starting from opaque text and finishing transparent. It follows the card's original background gradient. Content that fits still stays fully opaque; unusually short viewports keep the top 40% clear. Updated the existing pixel checks and dark/light baselines.


## Selection-handle drag fix — 7 November 2026

Reproduced accidental deselection with an actual native handle pointer-down: the editor's outside-tap callback collapsed its range and unfocused it because Quill renders handles in an overlay. Added per-block Material selection controls that register handles in the editing tap-region group and recognize Quill's padded 48 px handle touch targets. The handle geometry and appearance remain native. Controls stay stable through ordinary editor rebuilds and reset with the block controllers during structural changes. Two Android regressions drag both ends across wrapped words with the IME open, from the visible handle and padded edge; they also apply Bold and verify an actual outside tap still clears selection.


## Multiline blocks and deliberate exits — 7 November 2026

Code, Callout and Quote now share Enter behavior: a newline stays in the block; Enter on the last empty line exits into Text after the parent's subtree, consuming only that final empty line. Enter in an empty structured block converts it to Text in place. Added an icon-only New line in block action beside Text inside the + submenu and a Shift+Enter bypass for any editable block, so blank lines and multiline list items are possible without changing normal Enter/list numbering. The slash command consumes its typed command. Existing + → Text can still insert a paragraph immediately after a filled block. Multiline Callout Markdown export now prefixes every line so its contents stay together.


## Structured blocks, value copying and list alignment — 7 November 2026

Refined Code/Quote frames in both themes, added exact code copying and separate value-only copy buttons for explicitly labelled account/password Callouts. Feedback stays inside buttons and preserves selection/focus; Android credential clips are marked sensitive. Added native clipboard handling without new dependencies or permissions. Shared measured marker gutters fix child paragraph/list alignment, wide ordinals and accessibility text sizes across editor, history and home previews. See `docs/BLOCK_POLISH.md` for usage and manual update steps.


## Compact platform login blocks — 7 November 2026

Added Login details to the + block types: direct free-form platform/site, account ID and password fields. Passwords are obscured by default, with small copy/reveal controls. Filled entries collapse into compact rows; Find login filters metadata and copies from read-only results without scrolling through a long note. Native field caret visibility follows the existing keyboard/pill reveal behavior. Normal note autosave, owner-scoped offline sync, version history, search, movement and drag-delete/Undo include the new fields. Labelled legacy Callouts convert conservatively, and old large copy buttons become compact icons. Home/search/share previews omit new login passwords; explicit Markdown export retains them. Existing note storage remains in use, without adding encryption. See `docs/LOGIN_DETAILS.md`.

Manual setup: install 1.0.16 as an Update over the existing app. No new Firebase settings, rules publication, dependencies or permissions are needed. Use the same account for Google sync; other devices should use the current app before reading these new blocks.


## Editor actions and alignment — 7 November 2026

Fixed Login details icon/text alignment with a shared gutter and centered fields. Reordered common block/format/home-selection actions ahead of layout and appearance controls; Finish editing is fixed on the main pill. Quote and Callout gain small exact-content copy icons. Shared rounded checkbox marks, subtle borders and completed text styling now match across editor, history and cards.

Replaced the link-only URL prompt with a proper add/edit form: display text, caret insertion, captured selection, inline validation, bare website/email normalization, copy/open/remove and one-step Undo. Updating an existing URL retains mixed rich text; removing it keeps the words. The pinned Quill zero-length link-removal rule is avoided when clearing pending typing style. Launch failures are handled, and a stale form cannot apply to a replaced controller or another account. The already-resolved URL launcher is now a direct dependency without a package upgrade.

Manual steps: install 1.0.17 as an Update, then check the controls and link flow with the phone keyboard. No Firebase setting, rules change, migration or new native permission. See `docs/EDITOR_ACTIONS.md`.


## Plain checkboxes, smaller headers and direct link opening — 7 November 2026

Removed checkbox row backgrounds/borders in editor/history/cards and replaced the offset rectangular ink effect with the aligned tick animation. Removed the old checkbox row inset from nested continuation layout. Quote/Callout headers now use 11 px labels, 30 px copy controls and reduced padding. Links have a distinct accent tint/dotted underline and a small launch control before their block text, usable in reading or editing mode; multiple distinct destinations use a chooser above the keyboard. Adjacent styled fragments and repeated destinations share targets. No decorative characters or embeds are added to note data, and the editable subtree remains mounted when links appear/disappear.

Manual steps: install 1.0.18 as an Update and check the phone keyboard/browser. No Firebase setup, schema/rules/dependency/permission change. See `docs/COMPACT_BLOCKS.md`.


## Compact inline presentation and block-copy gestures — 8 November 2026

Checkbox row height now follows the first text line, removing automatic extra gaps while respecting user spacing. Quote/Callout use content-first frames without header rows. Callout's account/password detection and separate value-copy controls are removed; existing content is preserved. Highlights use rounded, theme-resolved accent paint. Each linked run gets a minimal inline arrow, without an icon background or whole-paragraph gutter; nearby destinations launch directly, while linked words retain native text selection.

Hold a reading block for 650 ms, then move left into Delete or right into Copy. The hovered circle grows; leaving it or cancelling the gesture does not act. Existing vertical reorder and subtree movement remain. A private owner-scoped in-app clipboard captures the complete typed subtree; the destination note's Paste block action creates new IDs and one Undo step. Root pill Copy/Paste and the temporary Paste notice provide alternatives. Copies survive navigation but clear on account change or app close, and do not use the system clipboard.

A pinned local Flutter Quill 11.6.0 source copy adds zero-document-length decorative spans, rounded highlights, handled gesture isolation and safe live-composition disposal. Changes are documented in `third_party/flutter_quill/NEXA_PATCH.md`; note JSON and Delta remain compatible.

Manual setup: install 1.0.19 as an Update, without uninstalling. No Firebase configuration, rules deployment or new Android permission is required. Check selection, browser launching, drag target feel and copy/paste with the phone keyboard. See `docs/BLOCK_INTERACTIONS.md`.


## Short swipe actions and compact task rows — 8 November 2026

Replaced edge Copy/Delete targets with short left-Copy/right-Delete gestures after the existing 650 ms hold. A 72 px threshold arms an inline action strip; directional intent protects vertical reorder, and retreat/cancellation does not act. Typed subtree copying, owner isolation and Undo remain. Lifted feedback paints around the original child without changing its constraints, wrapping or nesting; horizontal motion is handled separately from Flutter's vertical reorder proxy.

Checkboxes are circular, text-sized marks with ordinary word spacing and zero automatic vertical row padding/margin. Shared editor/history/card rendering and measured checklist indentation now agree; auto card estimates remove legacy checklist spacing. Manual gaps remain. Main tools become a compact centered capsule, with +, Formatting, optional Paste, Block actions and Finish editing. Movement is first in the Block actions submenu, followed by nesting/copy/spacing; all submenus remain in the pill.

Manual setup: install 1.0.20 as an Update without uninstalling. No Firebase configuration, rules publication, code edits or native permission changes. Check the gesture feel and keyboard on the phone; no Android device was attached during this pass. See `docs/SWIPE_POLISH.md`.


## Gesture locking, optional copy icons and nine accents — 8 November 2026

Swipes now center their icon/label in the actual revealed lane. A recognizer-level axis filter prevents horizontal swipes from producing vertical gaps or page scrolling; vertical reordering retains its own gesture until release. Circular checkboxes grow from 16 to 22 px in the editor while retaining text-line row spacing and shared nested alignment.

Settings → Editor independently enables Quote and Callout copy icons. Defaults remain on; device preferences persist across restarts without touching note/history data. Mint, Peach, Coral and Slate join the original five accents. The tested note-color enum was published through Firebase Console after owner access was restored, without CLI access or other rule changes.

Manual setup: install **1.0.21** as an Update over the existing app, without uninstalling. No Firebase configuration, code edits or new permissions are needed. Check gesture feel on the phone; no Android device was attached during validation. **203 Flutter tests**, **12 local rules tests**, clean analysis and release artifact checks pass. See [usage and screenshots](GESTURE_SETTINGS.md).


## Writing rhythm and clearer inline styles — 8 November 2026

Restored gentle checkbox breathing room: 3 px above/below and an 8 px circle-to-text gap at normal editor size, scaling with text. Large 22 px circles remain. Editor/history/cards share these dimensions and nested alignment, and automatic home-card measurements include the spacing.

Rounded accent markers are visually distinct from outlined monospace inline code on neutral inset surfaces. The shared presentation renderer paints both in editable and read-only views; overlapping code/highlight retains both visual identities without changing saved text offsets. Solid circular bullet marks share the first line's center. Callouts use a soft gradient panel, tonal icon badge and aligned optional copy action without a heading row.

Manual setup: install **1.0.22** as an Update without uninstalling. No Firebase setup/rules publication, code edits, new dependencies or Android permissions are needed. The existing sync/history data format is unchanged. See [usage](WRITING_RHYTHM.md).

Validation: 208 Flutter tests, clean app/shared-renderer analysis, reviewed dark/light normal/enlarged-text captures and release APK signature/resources/integrity checks pass. Real-phone checks remain pending.


## Consistent multiline Enter and trailing links — 8 November 2026

Text and all heading levels now share the existing structured-block Enter behavior: newline inside, then Enter on the final blank line exits to Text after children. Lists keep their single-Enter continuation/empty-item exit. Explicit soft breaks retain deliberate gaps. An empty heading becomes Text; empty Text accepts a blank line before a subsequent Enter creates a block.

Link controls follow the entire contiguous URL run, including mixed inline formatting and active IME composition, without entering source text. The editor composition splitter reads source characters rather than decorated spans; fast taps on distinct link controls cancel the old tap timer before tracking a new one. Home inline code gets a quiet neutral fill/ink/outline; editor/history code remains unchanged. Callout keeps its panel but loses the icon's badge background.

Manual setup: install **1.0.23** as an Update without uninstalling. No Firebase changes, code edits, dependencies or new permissions are needed. See [usage](ENTER_AND_LINKS.md). Real-phone verification remains pending.

Validation: 214 Flutter tests, clean app/changed-editor-file analysis, reviewed dark/light normal/enlarged-text captures and verified release signature/resources/integrity pass. No physical phone checks were performed.


## Existing labels, note opening colors and AMOLED — 8 November 2026

Added a shared searchable existing-label picker in the editor and home selection pill. Bulk changes preserve mixed/untouched labels and re-read notes before writing. New notes created inside a label filter receive that label atomically. The picker supports new names, Cancel/Apply, editor Undo, short-screen keyboard layouts and closing on account change. Existing labels[] autosave/sync remains in use.

Note opening paints the intended paper canvas immediately and carries its exact theme through the Hero overlay, retaining the soft fade. AMOLED black is a persistent device preference under Appearance, used by Dark/System-dark for pure-black home/editor canvases while retaining accents and leaving Light unchanged.

Manual setup: install **1.0.24** as an Update without uninstalling. No Firebase configuration/rules publication, code edits, dependencies or new permissions are needed. See [usage](LABELS_AND_AMOLED.md). Physical phone checks remain pending.

Validation: 225 Flutter tests, clean analysis, reviewed label/AMOLED/transition captures and final APK package/signature/resources/integrity checks pass. Physical-phone and live cross-device checks remain pending.


## Smoother note, grid and pill motion — 8 November 2026

Hero flights keep the editor at a fixed viewport and animate its paint, avoiding rich-text reflow on every frame. Note colors/AMOLED remain captured in the overlay; corners ease from card to document. Grid tiles keep stable keys and only newly encountered cards animate with a short capped stagger. Hidden home stops remeasuring the grid during editor autosave and refreshes when returning.

Pill rails cross-fade/slide with inactive outgoing tools; editor/home capsules resize smoothly. Shared timings and Android reduced-motion support cover these custom transitions. A controlled old/new layout test measured 16 versus 0 document layouts over the same 16 forward animation frames; this is a layout measurement, not a phone FPS claim.

Manual setup: install **1.0.25** as an Update without uninstalling. No Firebase configuration, rules publication, dependencies, permissions or code edits are required. See [motion behavior and checks](SMOOTH_MOTION.md). Real-phone frame profiling remains pending because no Android device was attached.

Validation: 230 Flutter tests, clean analysis, three reviewed transition captures and release signature/resources/integrity checks pass. Real-device frame profiling remains pending.


## Lazy home scrolling and image blocks — 8 November 2026

Home now builds viewport/cache-range cards lazily while preserving variable heights and wide tiles. Cached text measurements, bounded card previews, lightweight read-only Hero flights and lazy editor controllers reduce work during scrolling and note entry. The reverse transition completes before the hidden home resumes full sorting. Animations and reduced-motion support remain.

Added full-width, natural-aspect, rounded image blocks through Android's system picker. Background JPEG optimization, private account-scoped files, owner-only image documents, ordered bounded uploads, restore/download, block copy/paste, history previews and Markdown/image ZIP export are included. Missing/corrupt attachments leave a durable pending draft and surface an actionable error.

Manual setup: install **1.0.26** as an Update without uninstalling. Update other devices before opening image notes. Google backup requires the same account and a **Synced** status before clearing app data. Tested image rules were published to `YOUR_FIREBASE_PROJECT_ID` through its Console with explicit user approval; no further Firebase step, CLI login, billing change, new dependency, permission or code edit is needed for this workspace. See [image/scrolling usage](IMAGES_AND_SCROLLING.md) and [published-rule proof](setup-proof/image-rules-published.png).

Validation: automated Flutter, native app and local emulator rules checks plus reviewed dark/light image/transition captures are recorded in [VALIDATION.md](VALIDATION.md). Structural reductions are measured in tests; physical phone frame timing and live cross-device recovery remain pending because no Android device was attached.


## Table blocks — unreleased source, 8 November 2026

Added a 2×2 table block with stable rich-text cell IDs, horizontal scrolling, adaptive row heights, selected-cell formatting/link controls, keyboard Next/Tab navigation and a contextual pill for row/column edits, header toggle and alignment. Only one cell editor is live per table. Existing block reorder/swipe/clipboard, Undo/Redo, search, local persistence, Google note/history JSON and read-only previews include tables. Markdown exports preserve headerless/rich tables with escaped HTML markup.

Manual setup: no Firebase/config/rule publication, dependency, permission or code edit is needed. Source can run with the existing Flutter setup. Update all devices before editing table notes when a table-enabled build is provided. See [usage and compatibility](TABLE_BLOCKS.md). **No APK build or installation was performed, per the user's request.** The current downloadable release remains 1.0.26 and does not include this feature.

Validation: 260 Flutter tests pass, static analysis is clean, and four dark/light captures were reviewed. See [validation](VALIDATION.md). Physical-phone and live Google cross-device checks remain unverified for tables.


## Find inside a note — unreleased source, 8 November 2026

Added a compact app-bar find mode through Note options and Ctrl/Cmd+F. Literal phrase matching covers title, rich-text blocks, table cells and safe Login Details metadata. Temporary highlights and wrapping Previous/Next navigation preserve original text, formatting, Unicode/IME positions, timestamps and Undo. Lazy navigation reaches deep blocks/code, table columns reveal horizontally, query selection retains the current result and canceled navigation cannot move a closed search.

Manual setup: none beyond the existing Flutter source setup. No Firebase/rule/native/dependency/permission change is needed. No APK was built, installed or uploaded; the current downloadable release predates Find and Tables. See [usage and limits](FIND_IN_NOTE.md). Physical-phone validation remains pending.

Validation: 270 Flutter tests and clean static analysis pass. Two new find captures and two changed menu captures were reviewed; all 85 golden comparisons pass normally. No APK was built.


## Image viewer and compact image blocks — unreleased source, 8 November 2026

Added note/history image viewing with pinch/pan, double-tap zoom, reset and 1–5× controls, full-resolution optimized-image decoding, captured note themes and reduced-motion support. Share attaches a verified JPEG; Save a copy uses Android’s single-destination document picker and a native worker. Missing images can retry, canceled saves stay quiet, feedback expires and account changes/parent purge close the viewer.

The replace icon now uses 55% opacity with a 48 px hit target. Removed the separate text-below-image row; the existing + → Text inserts the paragraph. Compact image padding retains deliberate inter-block gaps and ignores the final trailing gap. Long-hold block gestures remain intact.

Manual setup: none beyond the existing Flutter setup. No Firebase publication, dependency, new permission or code edit is required. Source/native tests and reviewed captures are recorded in [VALIDATION.md](VALIDATION.md); usage is in [IMAGE_VIEWER.md](IMAGE_VIEWER.md). **No APK was built or installed**, and no file explorer was opened. The current release remains 1.0.26; physical-phone system-picker/share and zoom checks remain pending.


## Android 1.0.27 — requested APK delivery, 8 November 2026

Packaged the previously source-only Tables, Find inside a note and image viewer/compact image-spacing changes as a verified arm64 update using the existing signing certificate. Source version is 1.0.27+28 / Android 2028. Existing 276 Flutter and 12 native app checks pass; release package, Firebase resources, permissions, signature and archive integrity are verified in [VALIDATION.md](VALIDATION.md).

Manual steps: transfer [the APK](../releases/Nexa-Notes-1.0.27-Android.apk) to the phone, open it and choose Update without uninstalling. Update other devices before editing table notes; wait for Synced before clearing app data. No Firebase setup or code edits are needed. Nothing was automatically installed/uploaded and no file explorer was opened. Physical-phone validation remains pending.


## Android 1.0.28 — encryption, performance and keyboard continuity

Added per-note password encryption for title/blocks/labels/history/images, generic locked Home cards, private-session background dismissal, encrypted autosave/retry and owner-only sync support. Cached theme/filter/layout work and staged rich-editor construction reduce work during Home scrolling and opening/closing without removing animations. The image replace control is smaller and minimal; table cell navigation preserves its Android input connection.

Manual steps: install [1.0.28](../releases/Nexa-Notes-1.0.28-Android.apk) as **Update** without uninstalling. Update all devices, then open a note → **… → Lock & encrypt** and retain its password. First encryption of Google-backed notes needs a connection for history/images; protected edits then work offline. Wait for **Synced** before clearing data. Encryption-compatible owner-only rules were published through the authorized Firebase Console; no new config, dependency, permission, CLI access, billing or manual code change is required. No file explorer was opened.

See [lock/encryption usage](LOCK_AND_ENCRYPTION.md) and [validation](VALIDATION.md). Automated tests and reviewed captures pass; physical-phone frame timing and live cross-device recovery remain pending because no Android device was attached.


## PIN/fingerprint and Google recovery — unreleased source

Added per-note 4-digit PIN and optional strong fingerprint unlock using Android Keystore wrappers. New locks use random data keys; verified Google recovery is saved before initial encryption. Same-account reauthentication restores access after PIN/device-key loss and permits a new device PIN. Legacy notes keep the existing password and add recovery through **… → PIN & fingerprint** after one successful old-password unlock. Account sessions and cloud-history resolution remain scoped to the current account.

Table navigation now clears the previous cell's composing state and sends the destination input state immediately, preserving the keyboard and preventing stale text before typing.

Manual steps: the tested recovery rules were published through the authorized Firebase Console on 8 November 2026 at 10:09 pm IST, after explicit final user approval. No further Firebase setup is needed here. In a future PIN/recovery app build, sign in with Google, enable a lock, finish Google verification, optionally use the system fingerprint prompt and wait for Synced. Configure legacy notes before relying on recovery. Exact steps and limitations are in [PIN_AND_ACCOUNT_RECOVERY.md](PIN_AND_ACCOUNT_RECOVERY.md). No new Firebase registration, SHA, config file, billing or CLI access is required. Source-only update: no new APK or file explorer.

Validation: 297 full Flutter regressions, 21 native tests and 23 emulator rules tests pass. Final static analysis is clean; the final PIN wording check passes both UI tests against reviewed baselines. Physical-phone fingerprint/Google recovery remains pending.


## Android 1.0.29 — requested PIN/recovery release

Packaged the previously tested PIN/fingerprint, Google recovery, account-isolation and table composing-state changes as arm64 1.0.29+30 / Android 2030 with the existing signing certificate. APK validation and checksums are recorded in [VALIDATION.md](VALIDATION.md).

Manual steps: install [1.0.29](../releases/Nexa-Notes-1.0.29-Android.apk) as **Update** without uninstalling. Update all devices, configure new locks through **… → Lock & encrypt**, and migrate older password notes through **… → PIN & fingerprint** after unlocking once. Finish Google verification, optionally the biometric prompt, and wait for Synced. The owner-only recovery rules are already published; no further Firebase setup or code edits are required. No automatic phone install, upload or file explorer opening. [Recovery guide](PIN_AND_ACCOUNT_RECOVERY.md). Physical-phone verification remains pending.


## Lock setup and Google prompt correction — unreleased source

Initial setup now checks the server before launching Google, handles notes that have not synced their parent yet, reuses a recent verified Google session and reports safe stage-specific failures. Already-backed-up PIN/fingerprint settings no longer authenticate Google or upload a recovery key again. Actual Google recovery keeps explicit verification, with the existing five-minute server rules unchanged.

Manual steps on current 1.0.29: connect to internet, **Settings → Retry sync**, wait for Synced and retry setup with the same Google account. Keep app data intact. No Firebase/SHA/provider/config/permission or code setup changes are required. The corrected source is not in the already delivered APK; install a future requested build as Update without uninstalling. [Exact troubleshooting](LOCK_SETUP_TROUBLESHOOTING.md).

Validation: 308 Flutter tests, 22 native tests, 25 emulator tests and clean static analysis. The changed PIN wording capture was reviewed, with all 89 golden baselines compared normally. Exact physical-phone failure and live Google/fingerprint checks remain unverified because no device was attached. No new APK, installation, upload or file explorer.


## Stuck Offline / Retry sync recovery — unreleased source

Retry now overrides a stale device-network hint, silently refreshes the existing session, enables the Firestore SDK network, probes the current owner's collection from the server and reconnects active cache-only or failed listeners. Only a full server snapshot plus durable upload/history acknowledgements can show Synced. Typed redacted diagnostics distinguish reachability, authentication, access, quota, setup/data and unknown errors; queued edits do not erase them. Settings shows Retry sync and Connecting progress with coalesced requests.

Validation: 320 full Flutter tests / 90 golden baselines and clean analysis; 58 focused sync/history/image/session/transport tests. Previous unchanged native/rules baselines remain 22/25. No physical-phone claim: user is away from the PC.

Manual setup: no additional Firebase/SHA/provider/config/index/permission/dependency or code edits. The existing 1.0.29 APK is unchanged; these corrections need the next requested APK, installed as **Update**. Keep local app data intact while sync is unconfirmed. In that next build use **Settings → Retry sync**, wait for Synced, then retry lock/recovery setup. Report the safe diagnostic tag if it still fails. [Exact steps](SYNC_RECOVERY.md). No new APK, installation, upload or file explorer.


## 1.0.30 APK packaging — 9 November 2026

- Packaged the validated lock/reconnect corrections: **320 Flutter tests, 90 golden baselines**, clean analysis; preceding native/rules checks **22 / 25** remain applicable. No new implementation changes beyond the version bump.
- Release APK identity/version **1.0.30 / 2031**, arm64, API24–36, same certificate as 1.0.29, unchanged permissions, backups disabled, Firebase resources, native/Flutter fix markers and ZIP integrity verified. **24,478,336 bytes**, SHA-256 `d38f8abb27330d3a223b7eca01a8dce1e669626855c6bbd33e44ee1de55ac130`.
- Uploaded the verified artifact to private Google Drive: [download](https://drive.google.com/file/d/1iZg7xPHmUEuyi71iLCggFBAgrTY1UOid/view). Upload complete and filename/Download action verified; [proof](setup-proof/apk-1.0.30-in-drive.png).
- Install as Update, then Settings → Retry sync and retry locking. No Firebase setup/publication or code edit needed. Phone unavailable: actual network/Google/fingerprint outcome remains unverified; wireless debugging follows only if the issue persists. No device installation, data clearing or file-explorer opening. Earlier unreleased entries below/above describe their original validation times and are superseded for packaging by this entry.


## 1.0.31 table upload fix and wireless phone validation — 9 November 2026

- Wireless ADB connected to the Samsung SM-S711B. Installed 1.0.30/version2031 reproduced `[upload/unknown]` in Settings after Retry while Firestore was reachable. Earlier scoped process logs contained transient DNS failure; phone network settings were not modified. Raw process logs remain outside the workspace in a temporary file; no logs containing private note data or credentials are published.
- The original table row lists fail the actual Android Firestore 27.1.0 write parser with `Nested arrays are not supported`. A cloud-only codec wraps each row in a cells map, and the table decoder accepts maps or original lists. Portable local JSON/encryption plaintext/history fingerprints stay stable. The shared synthetic fixture passes Dart encoder checks, real SDK parsing and emulator owner-write/read. Added a test-only SDK dependency; no release dependency, permission, rule or configuration expansion.
- **325 Flutter tests / all 90 golden baselines pass**, `/tmp/nexa-table-sync-full.log`; analysis clean, `/tmp/nexa-table-sync-analysis.log`; **24 native tests**, `/tmp/nexa-table-sync-native.log`; **26 emulator tests**, `/tmp/nexa-table-sync-rules.log`. The initial transport test incorrectly assumed equal-timestamp ties skip writes; corrected it to verify the newer-cloud-winner case without changing established conflict behavior.
- Built 1.0.31+32 / Android2032, same certificate/permissions as 1.0.30, arm64/API24–36, backups disabled, Firebase resources and ZIP integrity verified. **24,478,336 bytes**, SHA-256 `7cf6d0ed7dc25b6a639b0f9356a4b3aa0c5052395c221a5e7c70a633ef5b6634`. Preserved prior release APKs.
- Updated the connected phone with `adb install -r`, retained app data and sign-in, opened Settings and verified **Synced**. [Phone proof](setup-proof/sync-fixed-1.0.31.png). No sign-out, data clearing, PIN/password entry or user-note editing was performed. Live current-account sync is verified; biometric/Google recovery and reinstall/cross-device tests remain unverified.
- Uploaded verified APK privately to [Google Drive](https://drive.google.com/file/d/1NwLA63ql07HX4F9Wur2wXrqi52yg9GT7/view); [upload proof](setup-proof/apk-1.0.31-in-drive.png). No file explorer was opened. Update other devices to 1.0.31 for table compatibility; no manual Firebase setup.


## 1.0.33 fingerprint setup/unlock correction — 9 November 2026

- User confirmed Synced and PIN work, but enabling fingerprint in PIN & fingerprint fails. Scoped logs from a temporary signed diagnostic update show successful real system scan immediately followed by `configure:biometric_cipher_failed`. No biometric templates, PINs, aliases, keys, tokens or note contents were collected in the fixed diagnostic output.
- Corrected native CryptoObject cipher ordering: initialization before the prompt, original scope AAD + doFinal only after successful per-use strong authentication. Same AES-GCM packets/keys, enrollment invalidation and PIN/Google recovery; no authentication weakening. Failure codes are whitelisted; no provider exception bodies are displayed or logged. Temporary Dart lifecycle tracing was removed before final packaging.
- **331 Flutter tests / all 90 golden baselines pass** (`/tmp/nexa-fingerprint-final-full.log`); analysis clean (`/tmp/nexa-fingerprint-final-analysis.log`). **30 native tests pass** (`/tmp/nexa-fingerprint-availability-native.log`), including three authentication-order/scope/integrity tests with a synthetic gate plus real JVM AES-GCM, failure rollback retaining PIN access and diagnostic sanitization. Hardware behavior was separately checked by the user. Prior **26 Firestore emulator tests** remain applicable; no rules/data schema change.
- Built final 1.0.33+34 / Android2034, arm64/API24–36, matching previous signing certificate/permissions, backups disabled, Firebase resources/native markers/ZIP integrity verified. **24,560,256 bytes**, SHA-256 `798e9b489f9aa96ed227eeb19ed6a75209508fb66ea767ffda63010affad1c8c`. Installed with `adb install -r`, retaining data and sign-in. User confirmed successful fingerprint setup on 1.0.32 and subsequent fingerprint note unlock after the 1.0.33 correction. No secret entry or real note editing by the agent. Google reinstall/recovery and physical FPS remain unverified.
- Delivered [private Drive APK](https://drive.google.com/file/d/1MFfFB5h_C-wMNj9jgwv3SGFZ4Ib3pQZU/view); [upload proof](setup-proof/apk-1.0.33-in-drive.png). Previous releases preserved. No backend publication, CLI login, file explorer, new production dependency or Android permission.


## Master lock and table caret — source 1.0.34+35, 9 November 2026

- Replaced normal per-note PIN setup with Settings → Privacy → Master PIN & fingerprint. One account/device master PIN wraps independent note data keys. Strong biometric authentication opens first automatically; cancellation exposes PIN without looping. PIN rotation preserves existing wrapped note keys and ciphertext; Google reset reconnects old encrypted notes. The first verified migration is remembered using an account/master-key-bound, non-secret local marker, so additional notes can reuse the authenticated Google session.
- Existing encrypted notes/history/images and Google recovery records remain intact. Local legacy access is retired only after successful master wrapping and body verification. An unavailable Google migration can use an existing working local note PIN/password once. Password-only notes need original access and recovery enrollment. Account changes and real backgrounding revoke short-lived master capabilities. Master-setting system prompts preserve only the explicit current action; ordinary background relocking remains active.
- Home/Archive selection pill offers Lock notes, authenticates once, reports progress and skips already-locked notes. Each new lock still verifies cloud history and recovery. Failed batches retain completed locks and stop with the remaining selection/data available. No bulk decryption or permanent-deletion behavior was added.
- Table cell switching places the caret at the destination text end, clears prior IME composition, preserves the same editor/input connection and appends subsequent typing. Keyboard visibility and selection regressions pass.
- **342 Flutter tests / 91 golden files pass** (`/tmp/nexa-master-final-full.log`), including master PIN rotation, migration/reset, verification reuse, cancelled fingerprint/PIN fallback, offline old-PIN migration, multi-selection locking and the resume/background privacy cases. Static analysis clean (`/tmp/nexa-master-final-analysis.log`). **35 native Android tests pass** (`/tmp/nexa-master-native-tests.log`), including real JVM AES-GCM wrappers, account/note/epoch isolation, capability owner checks/revocation and recovery-marker reset binding. The existing strong-biometric cipher-order tests remain included. No Firebase rules/schema changes; prior 26 rules tests remain applicable.
- New [master lock guide](MASTER_LOCK.md) and [settings preview](../test/goldens/master-lock-settings.png). No new dependency/permission or Firebase setup. Firestore rules hash remains `c5e48812b5d62b501c194c5b95341d60a668ef323be07bdbaae498a11f968a8a`.
- **No 1.0.34 APK was built, uploaded or installed.** The 1.0.33 APK/checksum and its user-confirmed fingerprint result are unchanged. New master PIN setup, fingerprint scans and Google recovery on physical hardware remain unverified for this source update. No real note content or credentials were read/entered; file explorer was not opened.


## 1.0.34 APK built and installed — 9 November 2026

User requested installation on the connected phone. Built release arm64 APK 1.0.34+35 / Android2035 using existing signing/configuration. Same certificate and permissions as 1.0.33, backups disabled, Firebase resources/native master-access/AOT markers and ZIP integrity verified. APK **24,625,792 bytes**, SHA-256 `e9faa81831538845ad68e13ef317bdf5b64aaffd2ff46860b547b765d0659fbf`. [Artifact](../releases/Nexa-Notes-1.0.34-Android.apk) and [verification](../releases/Nexa-Notes-1.0.34-verification.json).

`adb install -r` succeeded on Samsung SM-S711B; Android reports 1.0.34 / 2035 with the same UID and original first-install timestamp. Launched the app and checked process/startup without opening private note content. No uninstall, data clear, sign-out, PIN entry, fingerprint scan or file explorer. This supersedes the preceding source-only delivery status. The 342 Flutter / 35 native checks and clean analysis remain applicable; no implementation change after those checks. Physical master setup/unlock/recovery remains user-verification pending. No new Firebase/manual cloud setup or permission.


## Native-size note transitions — Android 1.0.35, 9 November 2026

- Removed scaled card/document Hero text, full-page fade and separate read-only opening preview. The actual editor is mounted once at its normal size and translated as a clipped/repaint-isolated page over 220 ms open / 180 ms close. Home ordering stays stable until close completes. Removed obsolete NoteHero/NoteFlightPreview source. Existing card/pill motion and 48 px overflow fade remain; reduced-motion bypasses navigation movement.
- **342 Flutter tests / 91 goldens pass** (`/tmp/nexa-motion-full-tests.log`); **analysis clean** (`/tmp/nexa-motion-analysis.log`); **35 native tests pass** (`/tmp/nexa-motion-native-tests.log`). Transition tests sample unit X/Y text scale, stable render-object identity and bounded layout forward/back; the 250-block case has a bounded actual editor with no preview handoff. Three intended opening-frame captures were updated and visually reviewed in Dark/Light/AMOLED; all settled-screen baselines pass unchanged.
- A reproducible profile harness uses a separate `com.nexanotes.nexa_notes.benchmark` app, Firebase disabled, 401 synthetic notes, a 180-block mixed document, open/close cycles and scrolling. A profile-only Activity retains its own foreground screen during a run without dismissing keyguard or changing phone settings. Both baseline and candidate profile APKs are saved in `/tmp/nexa-perf-baseline.apk` and `/tmp/nexa-perf-optimized.apk`. The first locked/off-screen attempt yielded zero frames and was invalid; the foreground-aware probe then waited for unlock. Phone unlock was requested, but no valid run completed, so physical FPS remains **unverified**. Synthetic app uninstalled after preparation. [Harness](../tool/performance/README.md).
- Built normal arm64 release 1.0.35+36 / Android2036 with the same signing certificate/permissions, backups disabled, correct Firebase resources and ZIP integrity. Verified the benchmark Activity/channel/Dart entry point and old `note-flight-` marker are absent from release. APK **24,625,792 bytes**, SHA-256 `79f2b0e8318d41f85bcaf05175f706ba4e6b2fb24fd833a563bf38af98812a07`. [Artifact](../releases/Nexa-Notes-1.0.35-Android.apk), [metadata](../releases/Nexa-Notes-1.0.35-verification.json).
- In-place `adb install -r` succeeded on Samsung SM-S711B; Android reports 1.0.35 / 2036, identical production UID/first-install time and a running app with no captured startup errors. No uninstall/data clear/sign-out of production app, real note reading, credential entry, scan, Firebase publication, permission/dependency change or file explorer. Master recovery and hardware motion feel still require user verification; no zero-lag/120-FPS claim.


## Home scrolling follow-up — 1.0.36

Replaced per-card offscreen fades with a matching 48 px surface blend, bounded hidden preview work and skipped recycled-card entrance tickers. Preserved current card styling and note motion. 345 Flutter tests / 91 goldens pass; analysis clean. Two baseline runs: 122/896 frames (13.62%) over the 8.33 ms stage budget; two final runs: 37/919 (4.03%). Pooled raster p90: 9.441 → 6.5 ms; UI p90: 2.127 → 2.314 ms. Physical results use the isolated synthetic workload; see [validation](VALIDATION.md). Built and installed Android2037 in place; no Firebase/manual setup or data migration.


## Photos and merging — 1.0.37

Added Gallery/Google Photos/Files source selection and adjacent rich-block merging through the pill, preserving formatting, hierarchy boundaries and one-step Undo. 369 Flutter tests / 93 goldens, 39 native tests and clean analysis. Built/verified Android2038 and installed via wireless debugging in place. No Firebase/manual setup or data migration. [Usage](PHOTO_PICKER_AND_MERGE.md), [validation](VALIDATION.md).


## Split blocks — 1.0.38

Added cursor-based split in the pill with rich formatting/type, hierarchy and single Undo preserved. 386 Flutter tests / 93 goldens pass; clean analysis. Native/rules unchanged. Android2039 installed wirelessly as an update with the same data identity. No Firebase/manual setup. [Guide](BLOCK_SPLIT.md).


## Details and tool organization — 1.0.39

Added compact custom label/value rows with sensitive value-only copy, labelled-text conversion, stable editing/keyboard Next, search, clipboard, locking and export. Simplified root pill into stable groups, moved nesting/spacing into their own submenu and removed the redundant New line command. 405 Flutter tests / 101 goldens and clean analysis; native/rules unchanged. Android2040 built/verified and wirelessly installed in place with retained data identity. No manual Firebase setup. [Guide](DETAILS_AND_EDITOR_TOOLS.md).


## Custom Details names — 1.0.41

Details headings can be renamed inline through the existing pencil/checkmark mode. Names persist through rows, save/copy/history/sync/locking and appear in previews/search/export. Blank/legacy headings keep Details. 413 Flutter tests / 103 goldens pass; analysis clean. Android2042 built/verified and wirelessly updated in place. Native/rules unchanged; no manual Firebase setup. [Guide](DETAILS_AND_EDITOR_TOOLS.md).


## Foldable Details cards — 1.0.42

Added an accent card surface and compact default-folded reading mode, inline editing and value copy. Hidden rows/editors are not mounted, read rows are stateless, folds survive scroll recycling and Find reveals matches without changing note/history. 418 Flutter tests / 105 goldens pass; analysis clean. Android2043 built/verified and wirelessly updated in place. No model/rules/native changes or manual Firebase setup. [Guide](DETAILS_AND_EDITOR_TOOLS.md).


## Note links, reusable templates, Calculation and label editing — development source

Added internal links through the existing Link dialog, searchable template libraries with note/block capture and insertion, safe live arithmetic, and global label rename/delete for normal notes/Archive/Trash plus template metadata. Main pill tools stay grouped; Home library tools live in the search bar to preserve heading width. Templates are device-local/account-scoped; created notes retain normal Google sync. Table totals are deferred as requested; no widget or APK build/install. Full regression 439 tests / 113 goldens passed, followed by 58 focused checks after the last slash-command fix. No manual setup. [Guide](NOTE_TOOLS.md) and [validation](VALIDATION.md).


## Android update — 1.0.43

Packaged and verified the note links/templates/Calculation/label management update as arm64 Android2044, then wirelessly installed over 1.0.42 after renewing the phone's ADB pairing. Same signing certificate/permissions, app UID and original installation time; startup error checks clean. No uninstall/data clearing, manual Firebase setup or file explorer. [Release and verification](../releases/README.md).


## Tables and Locked navigation — 1.0.44

Added configurable column Total/Average footers and live two-input multiplication columns, safe reference/error handling, copy/freeze/find/export/template support and cached exact decimal arithmetic. Existing tables omit new settings and preserve old history hashes. Added a privacy-preserving Locked section to the bottom navigation, collecting active/archived protected notes with existing authentication and selection tools. 458 tests / 121 goldens pass; analysis clean. Android2045 built, verified and wirelessly installed over 1.0.43, retaining UID/data identity with clean startup. No manual Firebase/native setup. [Guide](TABLE_CALCULATIONS.md).


## Login motion, automatic links and table keyboard reliability — 1.0.45

Matched Login Details disclosure to Details card height motion with stable field focus and reduced-motion support. Added automatic linked-word opening without a manual editing mode. Fixed stale-client keyboard writes, pre-frame table edit loss and delayed new-row selection. 466 tests / 121 goldens pass; analysis clean. Android2046 built, verified and installed in place. Physical Samsung keyboard checks passed seven Next actions and end-caret/new-row cases; the synthetic test note was moved to Trash. No manual Firebase/native setup or file explorer. [Guide](AUTOMATIC_LINKS_AND_TABLE_INPUT.md).


## Home, Account & Settings and Help — source after 1.0.45

Improved Home identity/account access, labelled Library and sync actions; grouped/searchable settings with last confirmed sync; contextual searchable guides, separate fictional practice notes, disabled-tool explanations and safe copyable diagnostics. No manual edit mode or new bottom tab. 477 Flutter tests / 125 goldens / 41 Android tests pass; analysis clean. Existing document visuals, bento rendering and selection workflows preserved. No release build/install or manual Firebase step. [Guide and previews](HOME_SETTINGS_HELP.md).

## Editor pill usability — source after 1.0.45

Kept common tools in stable root positions, fixed the contextual table shortcut outside the scrolling rail, added a thin overflow scroll indicator, and grouped cell alignment/table structure with parent navigation. Frequent table actions come first; disabled dimension controls explain their limits. Icon-only 48 px targets, +, selection and keyboard behavior remain. 484 Flutter tests / 129 goldens pass without regeneration in the final run; analysis clean. No release build/install or manual setup. [Guide and previews](EDITOR_PILL_USABILITY.md).


## Release and device verification — 1.0.46

Packaged the Home/settings/Help and pill updates. 484 Flutter / 129 golden tests and clean analysis carried into the version-only package change; all 41 native tests rerun successfully. Verified release identity, same certificate/permissions, Firebase resources and benchmark exclusion, then wirelessly installed Android2047 in place. Physical Samsung table keyboard, nested pill, save/restart, Settings/Help/report and theme checks passed; synthetic note cleaned up and Google session retained. No new FPS/recovery/photo-restore claim. No manual Firebase step or file explorer. [Device results](device-qa/2026-11-10/usability-1.0.46.json).


## Locked card names and minimal calculations — source after 1.0.46

Added an optional visible card name, populated automatically for new locks and after a legacy note's next authenticated unlock, with name-only Locked search and compact lock hints. Ciphertext/body/tags/history/images remain protected; named-envelope migration avoids body re-encryption and stale sessions. Simplified Calculation to an inline/wrapped expression/result row with smaller copy/help affordances, stable editor/IME identity, clear empty/error states and first-line equals alignment. 491 Flutter / 133 golden / 27 local rules checks pass; analysis clean. No release build/install, device access, Firebase production action or manual setup. [Guide](LOCKED_NAMES_AND_CALCULATIONS.md).


## Release and installation — 1.0.47

Packaged the locked card name/search and minimal Calculation changes, carrying forward 491 Flutter / 133 goldens / 27 local rules checks and clean analysis. All 41 Android tests rerun successfully. Verified Android2048 certificate/permissions/resources and ZIP integrity; wireless in-place installation retained UID/original installation date with clean startup. Existing private notes were not opened. No manual Firebase setup; older locked cards gain a name on their next normal user unlock. [Verification](../releases/Nexa-Notes-1.0.47-verification.json).
