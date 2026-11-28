# Reliability pass — improvement 1

## Current status

The automated reliability pass covers the editor, durable saves, reconnect, cache isolation, recovery, and restore behavior. On 7 November 2026, wireless ADB connected to the user's Samsung SM-S711B and baseline checks ran against its existing **1.0.8 / version code 2009** installation. New reliability source changes have **not** been installed or physically verified. After the subsequent editor/Trash/card fixes and Share to Nexa, the latest full suite has **83 passing Flutter tests**, **5 passing Android tests**, and clean static analysis; see `VALIDATION.md` for those source-only checks.

Per the user's instruction, this pass does **not** build or upload an APK. The package version remains 1.0.8+9. The existing installed 1.0.8 can be used to report baseline gesture/keyboard feel; physical verification of the new source changes needs a later test build when requested. No Firebase Console changes, CLI authorization, new accounts, or production test notes are required for the automated tests.

## Physical baseline — 7 November 2026

Two disposable notes, `NexaQA_20261107_A` and `NexaQA_20261107_B`, were created in the existing signed-in workspace. Personal notes were not edited. Home was filtered to the QA prefix before capturing evidence or selecting cards. Both QA notes were moved to recoverable Trash afterward; no notes were permanently deleted. The app was not reinstalled and its storage was not cleared.

| Check | Observed result on installed 1.0.8 |
| --- | --- |
| Paragraph and code typing | Entered text was visible above the pill and actual Samsung keyboard. |
| Keyboard closing | The three visible block bounds were identical before/after Back; only the pill moved down. |
| Hold-drag and reorder Undo | A held code block moved before the paragraphs without a grip icon; Undo restored the prior order. |
| Native selection and styles | Focused long-press selected a word. Bold, Italic and Underline applied successively. Blank-page tapping removed handles/highlight. |
| Home multi-selection | With the color submenu open, a second card remained tappable and the count increased from 1 to 2. |
| Manual card sizing | Small applied to both selected QA notes; the long Auto card changed from full-width to half-width. |
| Cold restart | After Saved · Synced, force-stop/reopen retained both notes, the long paragraphs, code, chosen size and formatted word. |
| Sync indicator | Home displayed Synced and editor displayed Saved · Synced. This is indicator evidence, not independent server/second-device verification. |
| Process diagnostics | App-specific Flutter/AndroidRuntime logs showed no crash. The error log contained only an Android ashmem deprecation message. |
| Drag-delete | **Unresolved:** hover displayed Release to delete, but the code block remained after release through ADB-injected touch. Repeated with explicit touch events and a continuous drag. Do not count deletion or deletion Undo as physically passed. |

QA-only evidence: [keyboard open](device-qa/2026-11-07/keyboard-open.png), [keyboard closed](device-qa/2026-11-07/keyboard-closed.png), [reordered](device-qa/2026-11-07/reordered.png), [styled selection](device-qa/2026-11-07/formatted-selection.png), [dismissed selection](device-qa/2026-11-07/selection-dismissed.png), [home multi-select](device-qa/2026-11-07/home-two-selected.png), [resized cards](device-qa/2026-11-07/home-resized.png), [formatting after restart](device-qa/2026-11-07/restart-formatted-note.png), [delete hover](device-qa/2026-11-07/delete-hover.png), [delete not completed](device-qa/2026-11-07/delete-not-completed.png), [QA cleanup](device-qa/2026-11-07/qa-trash.png).

A new regression covers deleting code near the document end, with a trailing empty paragraph, then Undo. It passes in the Flutter harness alongside the earlier parent/children deletion test, so it has **not** reproduced or resolved the phone result. Next investigation should distinguish actual finger release from injected-event behavior, using a debuggable test build when packaging is authorized. No speculative production gesture change was made.

Limitations: the rapid ADB bulk typing command entered only part of its requested long string; checks cover the text actually present, not a verified large paste. Offline/reconnect was not tested because Wi-Fi carried the ADB connection. Rotation, new Google sign-in, second-device convergence and reinstall restoration remain pending. This was an online cold-restart check, not offline durability verification.

## Automated evidence

Run from the project root:

```bash
flutter analyze --no-pub
flutter test --no-pub
```

The editor tests simulate Android gestures and keyboard insets. Sync tests use a controlled RemoteStore rather than a real Google account. Local persistence tests use real temporary files, including a filesystem path that makes writes fail and then becomes writable again. These checks do not establish device Google OAuth or production two-phone sync.

Reliability cases added in this pass:

- Failed local writes report a save issue, retain the in-memory draft/outbox, and are persisted successfully before uploading. They do not claim the draft is safely saved offline.
- Failed acknowledgement persistence retains its outbox entry in memory and on disk; an idempotent retry clears it after success.
- A broken or closed cloud watch cannot continue reporting Synced. Settings retry, reconnect and periodic retry can recreate the watch; simultaneous retries share one restart.
- Snapshot saves are serialized. Closing waits for them before the account's cache can be switched. Queued snapshots cannot hide a later stream failure.
- Two simulated devices converge with nested blocks, custom spacing, Archive and Trash included.
- Local-only retry catches storage failures and recovers without an uncaught lifecycle/settings exception.
- Trash cleanup rechecks current ownership and expiry after each disk wait, preserving notes restored during cleanup.
- Existing long-note typing, paste, rotation, selection, hold-drag, deletion/Undo, numbering, home selection and persistence tests remain in the full regression suite.

## Remaining physical Android checklist

Use a disposable note/account for restore/destructive tests. Keep existing personal notes installed until their cloud copy is verified. Do not clear app storage or uninstall while there are unsynced edits.

### 1. Writing and gestures

1. Create a note containing a long paragraph, three heading levels, nested numbered/bullet items, checklist, quote, code and callout.
2. Type at the end with the keyboard open; paste several paragraphs. Confirm the current line is visible above the pill and keyboard, near the screen midpoint when space permits.
3. Close/reopen the keyboard and rotate to landscape and back. Already-visible text should not jump merely because the keyboard closes.
4. Select a word, apply Bold and Italic, then tap the title, another block, and blank page space. The old range should clear; the formatting tools should preserve it while applying consecutive styles.
5. Leave editing and hold a block for about 0.65 second, then reorder it. Drag it to the delete target and Undo. Check that children move/delete/restore with the parent and focused text still supports native selection.
6. Select multiple home cards while the action/color/size pill is open. All cards remain tappable and the selection count remains visible.

### 2. Offline save and restart

1. Sign in normally and wait for Synced on a disposable note.
2. Enable airplane mode and ensure Wi-Fi is also disconnected.
3. Add a unique sentence, modify a nested item and checklist, and leave the note after the editor confirms local saving. Offline is expected for cloud status.
4. Force-stop Nexa Notes through Android Settings → Apps → Nexa Notes → Force stop. Reopen it without clearing storage. Verify every edit remains.
5. Reconnect, wait for Synced, and verify the latest content on the second device.

### 3. Two-device conflict and restore

1. Sign in to the same Google account on devices A and B. Create a uniquely titled disposable note on A and wait for Synced; verify it appears on B.
2. Put A offline. Edit/sync on B, then make a later edit on A. Reconnect A and verify the timestamp winner converges on both devices, with nesting and spacing preserved.
3. Archive another disposable note and put a third in Trash. Verify all three states on B.
4. Only after the cloud copies are confirmed, reinstall on a disposable test device and sign in to the same account. Verify active, Archive and Trash notes, formatting and labels restore. This is still pending; the in-memory cloud tests are not a substitute.
5. During a future test build, verify Retry recovers a disconnected cloud listener and errors remain visible until local storage succeeds. Do not deliberately fill a personal phone's storage; disk failures are covered by injected and real-filesystem automated tests.

## Remaining improvement order

1. Reliability: automated pass implemented; installed-1.0.8 baseline checked above. Resolve the drag-delete observation and verify new source/offline/two-device behavior before calling the physical pass complete.
2. Share to Nexa: source implemented; automated/native checks in `SHARE_TO_NEXA.md`, physical testing awaits a requested update.
3. Note version history: source and owner Console rules complete; 105 Flutter/9 emulator tests pass. Physical history/restore/offline/reinstall checks remain in `VERSION_HISTORY.md`.
4. Better search: source complete; 123 Flutter tests pass. Ranked contextual results, scope/filters and account isolation are covered; future phone checks are in `SEARCH.md`.
5. Home-screen widget: skipped as requested.
6. Optional privacy lock.
7. Visual consistency: source complete, 130 Flutter tests pass; previews/checks in `VISUAL_CONSISTENCY.md`. Toolbar customization remains a separate future feature.
