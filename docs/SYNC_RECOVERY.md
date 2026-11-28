# Sync recovery — 1.0.31

## Table upload failure diagnosed through wireless debugging

The installed 1.0.30 build reproduced `[upload/unknown]` on the connected Samsung phone after Retry, even after Firestore DNS resolution recovered. Original table JSON used `rows: [[cell, cell], ...]`. Firestore Standard forbids directly nested arrays: the pinned Android SDK parser reproduces the precise rejection without a network write. The plugin transaction boundary did not preserve a useful category for this native argument failure, leaving the app's safe generic diagnostic. A failing current-note upload could hold up later pending notes.

Version 1.0.31 uploads `rows: [{cells: [cell, cell]}, ...]`. It accepts both row formats on download and preserves local JSON, IDs, formatting, clipboard, encryption plaintext and history hashes. The same synthetic fixture passes the real Dart remote-store write, native parser, and owner-authenticated emulator write/read. Existing note data is retried intact; no data reset or production rules change is required.

The corrected APK was installed as an Update over 1.0.30 on the connected Samsung SM-S711B. Settings reached **Synced** after reconnection. [Phone proof](setup-proof/sync-fixed-1.0.31.png). Earlier logs also showed a transient `UnknownHostException` for Firestore; current reachability recovered without changing the phone's private DNS settings. Current-account sync is verified; Google recovery/PIN/fingerprint and reinstall/cross-device restoration remain separate checks.

Update every device to **1.0.31** before syncing table notes. [APK and steps](../releases/README.md). No Firebase Console/CLI/code edit is required.

The reconnect and diagnostic corrections below were introduced in 1.0.30 and remain included.

## Corrected behavior

- **Retry sync actually reconnects.** An old connectivity hint could leave the engine's online flag false, making Retry skip all cloud work. Explicit Settings/resume retry now overrides that hint, silently refreshes the existing Firebase session, enables the SDK network and performs a bounded server-only probe for one note under the current owner. It does not open Google Sign-In. Authentication refresh, SDK enable and the probe have their own bounded waits.
- **Cache-only listeners recover.** A Firestore listener can remain active with cached snapshots without emitting a terminal error. Retry now reconnects this case as well as failed/closed listeners. A fresh server snapshot also overrides a missed connectivity event at receipt time; later offline events still win while disk work is queued.
- **A probe is not a backup receipt.** A successful one-note probe and upload do not claim that the whole account was restored. Synced still requires the full listener to confirm a server snapshot, successful local persistence and no pending current-note/history work or visible failures.
- **Useful failures persist.** Connection, Google-session, access, quota, cloud-configuration, malformed-data and unknown failures are distinguished with fixed diagnostic tags. Unknown/data upload and listener failures are not labeled Offline. A listener's original error survives its following onDone; queued disk work/local edits cannot silently hide it. No exception bodies, paths, note contents or tokens enter these diagnostic messages.
- **Settings exposes the action.** Offline/error states now show **Retry sync**, with **Connecting…** and a spinner while the check runs. Duplicate requests share one operation; Retry/Sign out are disabled during that check. Informational cache-only/offline text uses the normal muted palette; genuine errors retain the error color.
- **Data stays durable.** Retry does not clear app data, remove pending upload IDs, mark an unacknowledged note synced, switch Google accounts or change conflict resolution. Late reconnects cannot install a new listener after account/engine closure. The server probe never reads recovery-key documents.

## Manual steps

1. Keep the existing installation and local data intact. While sync is unconfirmed, do **not** uninstall or clear app storage.
2. Install 1.0.31 as **Update** over the existing app. No code editing is needed.
3. Use **Settings → Retry sync** with an internet connection. Wait for Connecting to finish and the full account status to reach Synced. Retry itself should not open a Google account picker.
4. If it fails, report the fixed tag shown in Settings, such as `[session/auth]`, `[connection/access]`, `[upload/data]` or `[connection/network]`. This distinguishes server access from actual reachability without exposing private note data. A persistent authentication error may need an explicit account sign-in, while normal session refresh remains silent.
5. After Synced, retry note-lock setup. Initial recovery setup may still require fresh Google verification under the unchanged owner-only recovery rules. Ordinary PIN/fingerprint unlocking remains local.

**Firebase setup: none required here.** No project/provider/SHA/config/index/rule/dependency/permission change, CLI login or cloud publication was performed. The existing Standard Mumbai database and owner-only rules stay in use. Live current-account sync was verified on the connected phone for 1.0.31; real Google reinstall/recovery checks remain separate.

## Verification

Focused tests cover stale offline hints, real server proof, cache-only recovery, concurrent retry coalescing, close during a probe, denied server probes, durable outbox retention, unknown/malformed-data classification and failed/successful silent session refresh. SDK-boundary tests check enableNetwork, Source.server and the one-note current-owner limit. Settings tests cover explicit Retry, Connecting, disabled repeated actions, sign-out confirmation and large text. Updated offline/error captures were reviewed at full size. Full regression results are in [VALIDATION.md](VALIDATION.md).

![Offline Settings source](visual-qa/settings-offline-source.png)

References: [Firestore offline/cache metadata](https://firebase.google.com/docs/firestore/manage-data/enable-offline), [enableNetwork](https://pub.dev/documentation/cloud_firestore/latest/cloud_firestore/FirebaseFirestore/enableNetwork.html), [connectivity_plus limitations](https://pub.dev/packages/connectivity_plus).
