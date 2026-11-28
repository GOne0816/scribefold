# Master PIN and fingerprint — 1.0.34

Introduced in [Nexa Notes 1.0.34](../releases/Nexa-Notes-1.0.34-Android.apk) and retained in [1.0.35](../releases/Nexa-Notes-1.0.35-Android.apk). The connected Samsung phone has been updated in place; master-PIN entry and fingerprint setup must be completed by the user.

**Since 1.0.47:** card names become visible before unlocking and searchable in Locked. Body/private tags remain encrypted; older notes gain a name after their next ordinary unlock. [Name visibility and compatibility](LOCKED_NAMES_AND_CALCULATIONS.md). Version 1.0.47 has been installed in place on the connected Samsung phone.

## Use the master lock

1. After installing this update normally, open **Settings → Privacy → Master PIN & fingerprint → Set up master PIN**. Enter and confirm one 4-digit PIN yourself. Optionally enable Fingerprint unlock and complete Android's system scan. If a note is locked before setup, the same setup opens automatically. This PIN applies to all locked notes in the current Google workspace on this phone.
2. Open a locked note. If fingerprint is enabled, the system prompt opens automatically before any PIN field. Choose **Use PIN** on the system prompt, or cancel, to reveal the master PIN field. The app does not repeatedly relaunch the scan. The small fingerprint action lets you retry it explicitly.
3. Existing Google-recoverable notes keep their original encryption keys and content. The first connection to this master lock requests Google verification; a device-local marker bound to the exact random master key allows subsequent connections to reuse the signed-in account without forcing another verification. Internet is needed until each older note's key has been connected locally. Google may still require account verification if its session expires.
4. If that first connection cannot reach Google, choose **Use previous note access** and enter the old note's working PIN/password on this phone. Successful original access connects the note to the master lock; an already-backed-up note can do this offline. Failed migration retains the old access. An older password-only note without Google recovery needs its original password once and an online recovery backup; unlock it and use **… → Master PIN & fingerprint**. A password that was lost before recovery was enabled cannot be recovered retroactively.
5. On Home or Archive, hold one note, tap more cards, then use the bottom selection pill's **Lock notes** action. Authenticate/create the master lock once for the batch. Already locked notes are skipped. Each ordinary note's history and recovery backup are verified before encryption. A progress indicator stays in the pill; successfully locked cards leave the selection. Failure stops the batch, reports the completed count and preserves the remaining notes.
6. **Change master PIN** verifies existing master access, then lets you choose a new PIN. This rewraps the same master key, preserving all connected notes. The **Fingerprints** switch asks for the master PIN; enabling completes a real system scan. Turning it off keeps PIN access. Temporary sensor unavailability does not silently disable an existing registration.
7. **Forgot PIN? Recover with Google** verifies the same account and creates a new device master lock. Existing note recovery records remain intact; each synced encrypted note reconnects as needed. On another phone/reinstall, set up that phone's master PIN and use the same Google account. The master PIN and biometric keys are device-only; they are not uploaded or automatically shared across phones.

No Firebase Console, CLI, SHA, config file, security-rule or index change is needed for this update. Existing owner-only note recovery rules are reused. No extra Android permission or production dependency was added.

Wait for **Synced** before uninstalling or clearing data. Recovery restores access to a synced encrypted note; it cannot restore unsynced data, permanently deleted notes, missing/corrupted backup data or a lost Google account.

## Table cursor correction

Tapping or using keyboard Next/Enter to select another cell places the caret at the end of that cell's existing text. The same editor/focus/input connection is retained, IME composition is cleared, and the next typed characters append to the destination text. An empty cell starts empty. Tapping within an already active cell still uses normal text caret placement/selection.

## Implementation

- Each note retains its own random AES-256-GCM data key, immutable Google recovery record and authenticated note/image/history envelopes. Existing ciphertext is not rewritten merely to connect a master lock.
- A separate random device master key wraps those data keys using authenticated account/note/encryption-epoch scope. Native Android code persists only encrypted key wrappers. The master key uses the existing Keystore-bound, PIN-derived wrapper and per-use strong biometric CryptoObject flow; raw keys never cross into Dart.
- Changing the master PIN wraps the same key. Recovery reset creates a fresh master key; old note wrappers cannot decrypt under it, and note recovery reconnects them. The verification marker is a non-secret fingerprint of that exact random master key scoped to its account, not a saved PIN/token or an unlocked session.
- Master handles are short-lived capabilities owned by a dialog/batch, checked against the workspace and revoked on real backgrounding/disposal. Biometric results wait for app resume before a master capability or decrypted note becomes available. The existing private-screen cover and note relock behavior remain active.
- Old local note access is retired only after the master wrapper is written, reopened and verified against the existing encrypted note. Removing a note lock also removes its master wrapper. Initial locking still verifies cloud history and recovery before replacing ordinary data.
- The selected recovery trust model remains Google-account recovery: native code can retrieve a note's recoverable data key from that owner's private Firebase record. This is not a cloud-never-holds-keys design. See [recovery model](PIN_AND_ACCOUNT_RECOVERY.md).

## Verification

**342 Flutter tests / 91 golden files pass; static analysis is clean. 35 native Android tests pass.** Existing Firestore rules are unchanged.

The regression suite covers common PIN access to several independent notes, PIN rotation without changing ciphertext, verified Google migration/reinstall-style reset, persistent verification-marker binding, offline previous-PIN migration, wrong PIN, account isolation, key revocation, cancelled fingerprint fallback, app-resume races and Home batch locking. Native tests exercise real JVM AES-GCM and the Android worker; biometric ordering/enrollment-policy tests remain included.

The new source has not yet been tested with a newly configured master PIN and physical fingerprint on the phone. The user's successful 1.0.33 per-note fingerprint check applies to the preceding release, not this new master-lock UI. No PIN, scan or real note content was entered/read by the agent during this change.
