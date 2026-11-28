# Lock setup and Google verification — 1.0.30

The earlier 1.0.29 APK could report a generic lock failure after Google verification. Corrections are included in [1.0.30](../releases/Nexa-Notes-1.0.31-Android.apk). Old releases and Firebase rules are preserved.

## Why Google asked again

Nexa Notes remained signed in. Recovery-key access uses an extra Google verification, enforced by this project's rules with a five-minute authentication window. A refreshed token alone does not make an old sign-in recent. Version 1.0.29 always opened that Google prompt for setup.

The corrected source reuses a valid Google token authenticated less than four minutes ago, leaving a one-minute margin before the unchanged server limit. Older, missing, near-expiry, future-time or different-provider credentials require verification. Actual **Forgot PIN? Recover with Google** and failed-save recovery still explicitly verify the same account every time. Server rules remain authoritative; local claim inspection only controls whether a prompt is necessary.

Changing PIN/fingerprint for an already verified recovery key now stays offline and does not prompt Google or re-upload that key. First setup or legacy migration still needs internet, because encryption must not replace the readable original before recovery is confirmed.

## What was fixed

- A server-only, bounded connection/parent check runs before Google verification or new key creation. Offline attempts leave the note ordinary and show a connection-specific error without opening Google.
- New local notes whose parent has not synced cannot query their cloud versions under the owner-only rules. The client now first checks the parent on the server: a confirmed missing parent means there are no accessible cloud versions yet. Existing parents still fetch all authoritative history, without falling back to cached history; purged or already-encrypted parents fail closed.
- Lock setup distinguishes connection/history, Google verification, recovery backup, device PIN/fingerprint and encryption errors. Messages use only fixed diagnostic codes; no note text, credentials, keys or server response bodies are exposed. Feedback expires.
- Native recovery preserves safe HTTP/authentication/network failure codes instead of flattening them into one generic error. The recovery request's actual REST commit/readback JSON is tested against the local emulator.
- Setup explains the internet requirement and possible Google confirmation before starting. Owner checks remain across asynchronous operations.

## Related sync correction

The supplied Settings screenshot confirms the app is also stuck in Offline. [Offline sync recovery](SYNC_RECOVERY.md) documents the reproduced stale-network-flag/cache-listener bugs, explicit Retry action and silent session refresh. These additional corrections are also included in 1.0.30.

## What to do

1. Keep the note and app data intact; do not uninstall or clear storage. The screenshot's readable original was not replaced by a successful lock.
2. Use a working internet connection, then Nexa Notes **Settings → Retry sync**. Wait for **Synced**, then try **… → Lock & encrypt**. Initial setup may need fresh Google verification; choose the same account already used in Nexa Notes.
3. If it remains Offline/Sync issue, report that Settings status. No phone was attached through ADB during this investigation, so the exact native exception behind the supplied screenshot has not been confirmed. “Offline” is an app sync status, not proof that all internet access on the phone is unavailable.
4. Install 1.0.30 as **Update**, without uninstalling. If the issue persists, retain the diagnostic tag; wireless debugging is the next requested investigation.

No additional Firebase project/provider/SHA/config/permission setup or rules publication is needed. The existing five-minute owner-only recovery rules stay unchanged. Physical-device Google/fingerprint and OEM network behavior remain to be verified.

References: [Firebase reauthentication](https://firebase.google.com/docs/auth/flutter/manage-users#re-authenticate_a_user), [IdTokenResult auth time and provider](https://pub.dev/documentation/firebase_auth/latest/firebase_auth/IdTokenResult-class.html), [Firestore REST commit](https://firebase.google.com/docs/firestore/reference/rest/v1/projects.databases.documents/commit).


**1.0.31 sync correction:** table uploads now use Firestore-compatible rows. Current-account sync was verified on the connected phone. Update other devices to 1.0.31 before syncing table notes; see [sync diagnosis](SYNC_RECOVERY.md). Live Google/PIN/fingerprint recovery is a separate user check.
