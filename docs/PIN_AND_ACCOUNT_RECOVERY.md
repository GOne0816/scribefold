# PIN, fingerprint and Google recovery — compatibility guide

**Current 1.0.34:** use the [master lock guide](MASTER_LOCK.md) for the new shared device PIN and fingerprint-first unlock. The steps below describe legacy per-note setup in 1.0.33 and its recovery trust model.


Included in [Nexa Notes 1.0.33](../releases/Nexa-Notes-1.0.33-Android.apk). Install as an **Update** without uninstalling.

**Included reliability corrections:** [lock setup troubleshooting](LOCK_SETUP_TROUBLESHOOTING.md) covers recent-session reuse, offline PIN changes and missing-parent history handling. Those corrections and [Offline sync recovery](SYNC_RECOVERY.md) are included in 1.0.30.

## Using it

1. Sign into Nexa Notes with your Google account in Settings. Recovery requires that account and an internet connection. Keep using **Update**, not uninstall, when installing this build. Update **every device** to 1.0.29 before creating a new lock; 1.0.28 cannot read the new random-key envelope.
2. New note: open **… → Lock & encrypt**, choose and confirm a **4-digit PIN**, and optionally enable **Fingerprint unlock**. If fingerprints are unavailable, search Android Settings for “fingerprints” and enroll one, then reopen setup.
3. Complete the Google account verification and, if enabled, the system biometric prompt. The app verifies its server recovery record before encrypting the note. A cancelled/failed backup leaves the original ordinary note readable.
4. Unlock on this phone with that PIN or **Use fingerprint**. PIN/fingerprint work offline after setup. Failed PIN attempts incur a persistent cooldown after five failures, increasing up to one hour; they never wipe the note.
5. Forgot the PIN, reinstalled, changed phones, or lost device keys? Use **Forgot PIN? Recover with Google**. Verify the **same** Google account, then choose a new PIN/fingerprint setting for that phone. Recovery needs the previously synced encrypted note and internet access.
6. An older password-only note must first be unlocked with its existing password. Open **… → PIN & fingerprint** and complete setup. Its original password, content, retained history and image encryption remain valid; PIN/fingerprint and Google recovery are added. Previously unconfigured password-only notes cannot be recovered retroactively if the password is already lost.
7. Always wait for **Synced** before uninstalling or clearing data. Recovery restores encryption access; it cannot recover an unsynced document, permanent deletion, lost Google-account access, or corrupt/missing backup data.

## Protection and recovery model

New notes use a random 256-bit data key. The 4-digit PIN is a **device-only quick-unlock code**, not the cloud encryption key. Native code wraps access using Android Keystore, with an additional PIN-derived authenticated wrapper. PIN guessing limits are app-enforced, not a hardware PIN counter; a rooted/fully compromised running device is outside that protection. Biometric access requires a Class 3/strong biometric and a per-use Keystore CryptoObject. Biometric enrollment changes can invalidate that shortcut; PIN or Google recovery remains available.

Your selected Google-account recovery stores a recoverable data key in a separate private Firebase document at:

`users/{uid}/notes/{noteId}/recovery/{sha256(epochBytes)}`

This intentionally gives the Firebase project/backend the ability to recover the note. It is **not** a cloud-blind/end-to-end-encryption promise. Firebase project administrators can access these recovery records. The note body, private labels, images and history remain ciphertext in the ordinary synced/local note files.

Recovery records are immutable and bounded. Rules require the same owner, Google as the sign-in provider, and an authentication time within five minutes for exact reads/creates/idempotent writes. Listing keys is denied, stale token refresh alone is insufficient, and purged parents deny recovery. Recovery while locked cannot be deleted through the app rules. Removing a lock retires the known recovery record only after the cloud parent has become ordinary. Purged/orphaned server records may remain for administrative cleanup but are inaccessible through the app's recovery path.

Key traffic uses authenticated HTTPS directly from the Android worker, bypassing the Firestore client disk cache. The data key never enters Dart, SharedPreferences plaintext, note/history JSON, analytics or logs. SharedPreferences hold only device-bound wrappers/retry counters. No biometric image/template is read or uploaded. The app explicitly declares the normal USE_BIOMETRIC/USE_FINGERPRINT permissions and uses the official AndroidX Biometric 1.1.0 dependency. Both permissions were already present in the previous merged APK, so the packaged permission set is unchanged; no new billing or Firebase CLI access is required.

## Firebase setup for this workspace

The Android registration, Google provider and Mumbai Standard Firestore already exist. The tested recovery rules were published to `YOUR_FIREBASE_PROJECT_ID` through the authorized Firebase Console on **8 November 2026, 10:09 pm IST**. The draft matched the entire tested local file byte-for-byte before publication; Console confirmed a new starred current revision and removed the unpublished-changes banner. [Publication proof](setup-proof/recovery-rules-published.png). **No further Firebase setup is required in this workspace.** PIN/fingerprint and recovery are included in the downloadable 1.0.29 APK; the previous 1.0.28 APK does not contain them.

Published `firebase/firestore.rules` SHA-256: `c5e48812b5d62b501c194c5b95341d60a668ef323be07bdbaae498a11f968a8a`. No existing recovery key or note content was accessed during publication.

For another Firebase project, or if rules must be restored:

1. Open [Firebase Console → YOUR_FIREBASE_PROJECT_ID → Firestore → Rules](https://console.firebase.google.com/project/YOUR_FIREBASE_PROJECT_ID/firestore/databases/-default-/security/rules) using the project owner account.
2. Replace the editor contents with the **entire** `firebase/firestore.rules` file from this workspace.
3. Review the new `/recovery/{epochId}` match: owner-only fresh Google exact gets, immutable validated records, list denied, cleanup only after the parent is unencrypted or purged.
4. Publish and confirm that a new starred/current version appears. No additional SHA fingerprint, google-services.json, provider change or app code edit is needed.
5. On the phone, enable a note lock and wait for Synced. Verify PIN and fingerprint. On another updated phone, sign into the same account, use Google recovery and check the title, all blocks, history and photos before relying on it for important documents.

## Table fix included

Cell navigation now explicitly clears the previous cell's IME composing state and sends the destination editing state immediately and after the editor is reparented. The existing live editor/focus/input connection stays intact. Regression tests inspect visible rich text **before typing**, old/new saved values, the composition range, and the platform log for no keyboard hide/clear-client events.

## Validation and limits

Automated native tests exercise real AES-GCM PIN/device-wrapper cryptography (with a test-only key-store adapter), persistent retry timing, biometric key policy, immutable scoped recovery records, POST commit/readback verification and failed server backup. Dart tests cover device-key loss, PIN/fingerprint paths, Google recovery/new PIN, backup failure, retained legacy password/history, secure disk files and existing lock behavior. Widget tests cover PIN entry, hidden Home cards, wrong PIN, Google recovery and background privacy. Rules run in the real local Firestore emulator.

An actual physical fingerprint/Google reauthentication, OEM keyboard composing preview and live cross-device restore still require a connected phone. This has not received an independent security audit.

References: [Android biometric cryptography](https://developer.android.com/identity/sign-in/biometric-auth), [AndroidX Biometric](https://developer.android.com/jetpack/androidx/releases/biometric), [Firestore REST authentication](https://firebase.google.com/docs/firestore/use-rest-api), [Firebase reauthentication](https://firebase.google.com/docs/auth/flutter/manage-users).


**1.0.31 sync correction:** table uploads now use Firestore-compatible rows. Current-account sync was verified on the connected phone. Update other devices to 1.0.31 before syncing table notes; see [sync diagnosis](SYNC_RECOVERY.md). Live Google/PIN/fingerprint recovery is a separate user check.


**1.0.33 fingerprint correction:** per-use biometric cipher updates wait for successful system authentication. The user confirmed setup and fingerprint unlock on the connected Samsung phone. If setup failed earlier, unlock with PIN and enable fingerprint once in PIN & fingerprint. No new Firebase setup. [Details](FINGERPRINT_FIX.md).
