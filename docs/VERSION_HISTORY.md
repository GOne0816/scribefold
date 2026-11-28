# Version history — unreleased, 7 November 2026

Open a note → top-right **… (Note options)** → **Version history**. Select a dated version to preview its title, formatted blocks and labels, then tap **Restore this version**. The current content is checkpointed before restoration; app-bar Undo also reverses a restore during that editor session. Restoring keeps the note's current accent, tile size, pin/archive status and original creation date.

## When versions appear

- The first real content edit in an existing, nonempty editor session preserves the previous content. Further content edits checkpoint at most once every two minutes. The app saves the content immediately before the triggering edit, rather than recording each keystroke.
- A new blank draft has a two-minute grace period to avoid storing its first few letters as separate versions. Reopening a nonempty note starts a new session checkpoint.
- A remote timestamp winner preserves the local content it replaces. Every manual restore preserves the current content first, including an empty current draft.
- Title, block text/formatting/types/checklists/nesting/spacing and labels count as content. Accent, pin, sizing, archive and Trash actions alone do not produce versions. Changing only a block's generated ID does not duplicate content.
- History starts with this update; earlier edits made by older app versions cannot be reconstructed.

## Google sync and offline use

Each immutable revision is stored at `users/{uid}/notes/{noteId}/versions/{revisionId}`. A bounded JSON string contains title, blocks and labels; dates, a content SHA-256 and capture reason are separate fields. `storedAt` is a server timestamp. IDs are deterministic from the original edit time and content hash, so repeated uploads do not create copies.

The app retains up to **30 previous checkpoints per note**. Offline pending revisions can temporarily exceed that limit until acknowledged. The history screen hides a checkpoint identical to the current content. Server retention uses a server query after successful upload; it converges to the latest 30 during synchronization. Concurrent clients may briefly exceed that count.

History loads from Google when its screen opens, including after a reinstall or on another device. Versions already fetched, and all locally captured versions, remain available offline on that device. An offline device cannot display remote versions it has never downloaded. Local-only notes/history move into the Google account together when signing in. Accounts have separate local history files.

The checkpoint journal reaches disk **before** its replacement note, then the ordinary note outbox uploads before history. Failed local saves remain visible and retryable. History upload failures leave their durable queue intact, show Sync issue, and do not prevent subsequent current-note uploads or other notes' history. Reconnect, app resume, Settings Retry and the existing periodic retry drain the queue. Synced requires the note and history queues to be empty and a live server note snapshot. Wait for Synced before uninstalling or clearing storage.

A revision's cloud JSON limit is **800,000 UTF-8 bytes**. Larger snapshots stay on the device/pending and report a history sync issue; retry cannot bypass that limit. The current note still has Firestore's separate 1 MiB document limit. Preview/restore validates the saved content/hash; malformed cloud versions are skipped with a message instead of restoring partial data.

## Trash and permanent deletion

Moving a note to Trash retains its versions for recovery. Permanent deletion or 30-day expiry clears its local history immediately and queues explicit cloud subcollection deletion, because clearing a parent document does not delete its subcollections. Cloud cleanup retries when the app is online. The note tombstone prevents resurrection and new history writes after purge.

History cleanup is client driven. If all updated devices stay closed/offline, cloud revision cleanup waits for an updated signed-in app to run. The optional, undeployed `expireTrash` function currently clears the live note content; it does not sweep version subcollections. No billing upgrade or scheduled history job was deployed in this milestone.

## Firebase setup in this workspace

**Completed:** owner Console access verified; the tested `firebase/firestore.rules` was published to project **YOUR_FIREBASE_PROJECT_ID**, Standard Firestore `(default)`, Mumbai `asia-south1`, on **7 November 2026, 4:35 pm IST**. The active Console revision was verified and its editor content matched the tested rule text. Proof: [published rules](setup-proof/history-rules-published.jpg).

Rules SHA-256: `e0019d653529b3e3938a5cae8d82ed35fc633c5d7b89dbc0ab32bbffd7f42e88`.

No manual setup is required in this workspace. Existing Google Sign-In configuration, package name and signing fingerprints remain valid. No CLI authorization was used, no user notes were modified, and no APK was built, installed or uploaded. The installed 1.0.8 app needs a future requested update to gain version history.

For another Firebase project/checkout, after the normal [Firebase setup](FIREBASE_SETUP.md):

1. Sign in to [Firebase Console](https://console.firebase.google.com/) using that project's owner account and select the correct project.
2. Open **Firestore Database → (default) → Rules**.
3. Copy the complete `firebase/firestore.rules` file from this checkout into the rules editor. Preserve the existing note rules and the nested `versions` rules together.
4. Click **Publish** and confirm a new active revision replaces Unpublished changes. Do not use test/public rules.
5. Run the app with that project's existing Android `google-services.json`. No new SHA key, OAuth provider, composite index or code edits are needed for history. Default single-field indexing of `versions.capturedAt` must be enabled.
6. Use a disposable note for the physical checklist below; do not test by deleting personal data.

These are prototype rules: signed-in owners only, parent-note checks, exact fields/types/size bounds, immutable revision data and no resurrection. Firestore rules cannot parse/hash opaque JSON or enforce a cross-document count of 30; the client validates content and applies retention. Review the rules before broadly sharing the app.

## Validation

- `flutter analyze --no-pub`: clean.
- Full `flutter test --no-pub`: **105 tests passed**, comparing reviewed goldens normally.
- **16** dedicated history model/storage/sync tests cover cadence, rich restoration, metadata preservation, journal order, real-file failure/restart, offline outbox, another simulated installation, independent note/history errors, acknowledgement retry, retention, account isolation, purge cleanup, remote conflicts and corrupted content.
- **6** history widget tests cover dark/light list/preview/restore/Undo, loading/offline/error/Retry, failed restore recovery, account changes with a modal open, empty history and a narrow screen at 150% text size. The four new golden images and updated editor overflow icon were visually reviewed.
- Local Firestore emulator: **9 rules tests passed**, including the five existing note cases and four history cases covering owner queries/deletes, unauthenticated/cross-user denial, missing/purged parents, immutability, malformed/oversized documents and server storage timestamps. Emulator uses only `demo-nexa-notes`; no production data is used.
- Native Android files are unchanged in this milestone. The prior five native unit tests remain the latest Android-native verification; no APK packaging was run.

### Remaining physical checks after a requested app update

1. Sign in, edit a disposable nonempty note and open Version history. Preview and restore; reopen history and restore the checkpoint made before that restore. Check Undo and keyboard behaviour on your phone.
2. Go offline, edit/reopen the note, force-stop/reopen without clearing data and confirm both current text and local versions remain. Reconnect and wait for Synced.
3. On a second updated phone with the same Google account, open that note's history and restore a version. Verify the change reaches the first phone.
4. Only after verifying cloud copies, reinstall on a disposable test device and verify both current notes and on-demand history restore. This has not been physically verified by the automated simulated-installation test.
5. Use only disposable notes to verify Trash preserves history, permanent deletion purges it after reconnect, and another account cannot see the history.

Primary references: [Firestore data model and subcollections](https://firebase.google.com/docs/firestore/data-model), [transactions](https://firebase.google.com/docs/firestore/manage-data/transactions), [rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions), [ordered limited queries](https://firebase.google.com/docs/firestore/query-data/order-limit-data).


## 1.0.28 protected history

A locked note keeps imported versions inside its authenticated encrypted payload. Its private history sheet supports preview/restore after password unlock. First encryption fetches server history online and fails closed if it cannot preserve it. Subsequent autosaves/checkpoints remain encrypted, with storage-failure retry protection. See [per-note encryption](LOCK_AND_ENCRYPTION.md).
