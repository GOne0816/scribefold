# Share to Nexa — improvement 2

Implemented in source on 7 November 2026. No APK was built, installed or uploaded. The existing installed 1.0.8 does not yet contain this receiver.

## Use after the next requested update

1. In a browser or another Android app, open **Share** for a link or selected text.
2. Choose **Nexa Notes**. Expand **More** / the complete app list if Android does not show it in the first row.
3. On the first launch, choose Google sign-in or **Start on this device**. Shared text waits for that choice.
4. Nexa saves a new note locally and opens its ordinary editor. Edit the title/body as usual; autosave is already active. A supplied page title becomes the title; otherwise a web host or a short first-line title is derived. Standalone HTTP/HTTPS link lines become clickable links.
5. If a note was already being edited, Back returns to that draft. Earlier drafts are not replaced. Clearing the new note and leaving moves it to recoverable Trash.

Plain text, URLs, and a plain-text fallback for HTML shares are supported. Images, PDF files and attachments are outside this step. Links are saved as content; Nexa does not download pages or execute shared markup. Local-only/offline operation uses the existing note store; signed-in notes enter the existing sync outbox.

Manual setup: **none**. No Firebase Console action, new permission, new runtime package, SHA change, code edit or data migration is required. Android's share target will become available only after a future requested build is installed as an update. Do not uninstall or clear storage to test this feature.

## Implementation

- `android/.../ShareInbox.kt`: validates text MIME types, converts HTML-only input to text and keeps private pending receipts in committed SharedPreferences. Missing/blank/unsupported input and Recents replay are ignored. Oversized input and a full inbox are rejected with a message, without discarding queued shares. Text is limited to 120,000 UTF-16 units / 1,000 lines, supplied titles to 512 units, and the queue to 20 receipts. Valid supplied titles are preserved; generated first-line titles are shortened while the complete body is kept.
- `MainActivity.kt`: captures cold launch and `onNewIntent` deliveries; recreation does not enqueue the launch share again. A singleTask activity with the normal app affinity brings the running Flutter app forward rather than creating a second note workspace. Flutter routes/drafts remain in its Navigator stack.
- `lib/features/sharing/data/share_inbox.dart`: a small MethodChannel adapter; no third-party receiving package or new Dart dependency.
- `domain/shared_text.dart`: validated receipts become normal note/block JSON, preserving Unicode, paragraph boundaries and blank lines. Only HTTP/HTTPS lines receive link attributes.
- `application/share_importer.dart`: claims a receipt for the ready workspace, uses a stable note ID and acknowledges only after local persistence succeeds. Disk failure and failed acknowledgement retain retryable receipts. Existing edits and deletion/purge tombstones are never overwritten by replay. A receipt claimed before an account change waits for the original workspace; an already migrated guest note can acknowledge its original receipt.
- `presentation/share_receiver.dart`: waits for onboarding, auth readiness and foreground lifecycle. Serial draining coalesces notifications; multiple queued shares are saved and the last opens. The previous editor stays underneath. Route opening waits for account-cleanup callbacks; failed saves expose a dismissible Retry message. The persisted onboarding flag is read fresh, with a separate wake signal for Skip.

## Validation and limitations

Final results: **83 Flutter tests passed**, **5 Android/Robolectric tests passed**, and `flutter analyze --no-pub` reported no issues. The final Flutter run compared all reviewed goldens without regeneration. The existing arm64 APK hash remains `9ee3473df9bd75a9bfd02d42570d13f3a3eeea13f930cdf11f3164c88d4dc83b`.

Flutter tests cover cold/warm navigation, draft retention, first-launch local mode, save failure and Retry, repeated notifications, blank shared-note cleanup, channel message contracts, Unicode, blank lines, link attributes, title preservation, stable IDs, outbox persistence, real-file-store restart, failed acknowledgement, account changes and purged-note replay.

Android JVM tests use Robolectric SDK 34 to exercise actual Intent extras, HTML conversion, SharedPreferences, receipt recreation, immutable claims, acknowledgement, intentional repeated shares, Recents rejection, input/queue limits and failed commits. Kotlin and the merged Android manifest are compiled by the unit-test task; no APK packaging task is run.

Commands used:

```bash
flutter analyze --no-pub
flutter test --no-pub
# From android/, with Java 17 and the existing Flutter/Android SDK configuration:
./gradlew --offline :app:testDebugUnitTest -x :app:compileFlutterBuildDebug
```

The captured editor is [share-captured.png](../test/goldens/share-captured.png). Automated rendering/channel tests and Robolectric are not a physical Android Sharesheet test. The native share target, actual process-death/Recents behavior, keyboard feel and new-feature Google synchronization remain to be checked on a phone after an update is requested.

Physical checklist for that future update:

1. Share a browser URL with Nexa closed; verify one note, title and link.
2. Edit another note, switch to a browser and share selected text. Verify the new editor opens, then Back returns to the edited draft.
3. Reopen from Recents and rotate; verify no duplicate. Intentionally share the same text twice; verify two notes.
4. Use local-only mode without internet; share text and cold-restart Nexa without clearing storage. Verify content remains.
5. With Google enabled, wait for Synced and verify the shared note on a second device. Do not use uninstall/reinstall until cloud copies are independently confirmed.

Design references: [Android receiving shared data](https://developer.android.com/training/sharing/receive), [Android tasks and launch modes](https://developer.android.com/guide/components/activities/tasks-and-back-stack), and [Flutter platform channels](https://docs.flutter.dev/platform-integration/platform-channels).
