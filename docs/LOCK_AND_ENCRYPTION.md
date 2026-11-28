# Per-note lock and encryption — 1.0.28

**1.0.29 update:** [PIN/fingerprint and Google-account recovery](PIN_AND_ACCOUNT_RECOVERY.md) now extend this model. The text below documents the released 1.0.28 password-only APK; its no-recovery/cloud-blind key statements do not describe the new, explicitly selected Google recovery mode.

## Using it

1. Install 1.0.28 as an **Update** over the existing app. Do not uninstall. Update every device that edits these notes.
2. Open a note → **… → Lock & encrypt**. Choose and confirm that note's password (12–1024 characters; spaces and Unicode are preserved).
3. Continue editing as usual. Home shows **Locked note**, without its title, body, login details, image previews or labels. Tap it and enter its password to reopen.
4. Leaving the editor locks the note. Sending the app to the background also locks it and dismisses private history/search/viewer screens. Android screenshots/recent-app snapshots are blocked while a private session is active. An explicit system image picker or share/save operation temporarily keeps its initiating session alive.
5. The same Google account restores the encrypted note after reinstall or on another phone. **The same note password is still required. Google sign-in does not replace it.** Wait for **Synced** before clearing app data.
6. To make a note ordinary again, unlock it → **… → Remove lock** → confirm. Its content and history return to ordinary storage and sync. To change the password in this version, remove the lock and then encrypt with a new password.

**There is no password recovery.** The password and derived key are never persisted or sent to Firebase. Losing the password means losing access to that encrypted content. Use a strong, unique passphrase you can retain safely.

Existing Google-backed notes need a connection for their **first** encryption so all server history and required images can be imported before migration. Local-only notes can be locked offline. After initial encryption, protected editing/saving works offline; the durable outbox retries on reconnect. Missing images or unreadable/oversized history stop initial encryption rather than silently dropping content.

## What is encrypted

The title, labels, every block (including Login Details and table cells), private image references/dimensions and retained version history are compressed and encrypted locally. Each attachment is separately authenticated/encrypted. Firestore receives ciphertext, and the local notes/outbox/history files never receive decrypted drafts after locking succeeds. Decrypted photo files live in a random session-only temporary directory; closing removes them, and startup clears abandoned session directories.

The note ID, color, card size, timestamps, pin/archive/Trash flags, cipher attachment hashes/counts/byte lengths, salt and format information remain ordinary metadata. Search and bulk label assignment exclude locked content; unlock a note to edit its private labels. Explicit copies, sharing and saved image exports are deliberate plaintext outputs outside the encrypted note. The in-app block clipboard clears on lock; previously copied system clipboard content follows Android's existing behavior.

This encrypts the app's current note/history and managed image copies. Original gallery photos, previous exports, other applications' copies, old device backups, filesystem remnants and provider-retained backups are outside that scope. Removing old cache files is not a secure-erase guarantee. Ordinary notes remain unencrypted unless individually locked. Password masking in a Login Details block alone is a display feature.

## Format and implementation

- AES-256-GCM with a fresh cryptographic random 96-bit nonce and 128-bit authentication tag on every write. Note/image identity is bound through authenticated additional data.
- A random 128-bit salt per note; PBKDF2-HMAC-SHA-256, 600,000 iterations, UTF-8 password bytes and a 256-bit key. Android JCA primitives run on a dedicated worker. Dart receives an opaque, short-lived session handle rather than the key.
- Versioned envelope inside the existing `blocks` JSON; no new top-level Note fields or new cloud service. Envelope validation bounds compressed ciphertext to 600,000 bytes and decompressed content to 16 MiB. Up to 200 retained image references and 1,000 imported versions; previously retained history is preserved, and subsequent automatic history keeps at least 30 versions. Exceeding limits returns an error and keeps the draft available for retry.
- Local writes serialize; the first encrypted note/history payload reaches disk before its old plaintext journal is cleared. Failed saves retain the draft/key for retry. A failed background save keeps a privacy cover; password verification is required before returning to the draft to fix it.
- Ciphertext and attachment uploads complete before sync acknowledgement. Server cleanup removes obsolete ordinary history/JPEG documents only while the parent is still encrypted. Failed cleanup keeps the outbox pending. Owner-only rules reject new plaintext history and stale plaintext edits over a locked parent. An explicit remove-lock receipt identifies the current protection epoch; it is public compatibility metadata, not an authentication credential.
- Android API 24+ is the supported encryption target. No new permissions, dependencies, billing or CLI access were added.

All devices must use 1.0.28 or later for encrypted notes. Older clients cannot decrypt them. Protection-epoch checks reject accidental stale plaintext writes; this is still whole-note last-write-wins for simultaneous encrypted edits, not collaborative block merging.

## Firebase and validation

The tested owner-only schema changes were published through the Firebase Console to `YOUR_FIREBASE_PROJECT_ID` on 8 November 2026, 4:46 pm IST. The pasted rules exactly matched `firebase/firestore.rules`; Console showed a new starred version. [Publication proof](setup-proof/encryption-rules-published.png). **No further Firebase setup or manual code edit is needed in this workspace.** Another Firebase project must install its own Android configuration and publish the supplied rules using the existing [setup guide](FIREBASE_SETUP.md).

Native tests verify independent UTF-8 PBKDF2 vectors, an independently generated AES-GCM packet, tamper/wrong-key/wrong-identity rejection, fresh nonces, compression, key revocation and screenshot flags. Dart tests cover disk restart, hidden outer data, retained history/photos, coalesced saves, storage-failure retry, remove-lock, stale-client receipts, purge and private clipboard cleanup. Widget tests cover the form, generic Home card, wrong password, reopening and background dismissal of private history. See [validation](VALIDATION.md) for final release results.

This implementation has not received an independent security audit. Automated tests do not establish physical-device screenshot/keyboard behavior, live cross-device recovery or measured scroll frame rates; those require a connected phone.

Cryptography references: [Android cryptography guidance](https://developer.android.com/privacy-and-security/cryptography), [OWASP password storage guidance](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html).
