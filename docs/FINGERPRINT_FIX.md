# Fingerprint setup and unlock correction — 1.0.33

The connected Samsung SM-S711B accepted the fingerprint scan, but Nexa Notes failed while enabling fingerprint access. A temporary diagnostic update recorded only fixed stage/error codes: `BiometricPrompt: onAuthenticationSucceeded: 2`, followed immediately by `configure:biometric_cipher_failed`. The user confirmed that the failure happened in **PIN & fingerprint** setup. PIN and current-account Google sync already worked.

## Cause and correction

The biometric cipher submitted its scope as AES-GCM additional authenticated data (AAD) before launching the system prompt. AAD is a cryptographic update. A per-use Android Keystore key must be authorized before that update; Android can cache the failed update inside the cipher, so a later successful fingerprint scan cannot repair that operation.

The corrected path initializes a cipher without submitting data, passes it to the strong-biometric CryptoObject prompt, then supplies the same scope AAD and performs encryption/decryption inside the success callback. Both enabling fingerprint and unlocking use this order. Scope binding, AES-GCM integrity, per-use strong authentication, enrollment invalidation, key format, PIN wrapper and Google recovery remain unchanged. No authentication bypass or weaker biometric mode was introduced.

Native errors now use a small fixed diagnostic vocabulary for unavailable/invalidated keys, missing authentication, cipher/integrity failures and unavailable prompts. Neither logs nor UI expose provider exception bodies, aliases, PINs, note text, keys or tokens. Temporary lifecycle tracing is removed from the final source.

References: [Android biometric CryptoObject flow](https://developer.android.com/identity/sign-in/biometric-auth), [Android Keystore cipher AAD and cached errors](https://android.googlesource.com/platform/frameworks/base/+/78a3fdfbed02ccfaaf917fb1dc4c5bb37f26496b/keystore/java/android/security/keystore2/AndroidKeyStoreCipherSpiBase.java).

## Unlock callback and app resume

The user confirmed setup succeeds on 1.0.32, but scanning still leaves the note closed. A deterministic UI test reproduced a second issue: the native result can arrive while the system prompt still owns focus (`inactive`). Publishing a new private session at that point lets the normal resume privacy guard immediately relock it.

The final path waits for `resumed` immediately before publishing the decrypted session. Hidden/paused/detached state or a bounded timeout cancels the attempt and closes its temporary key; no private session becomes visible. Owner and current encrypted note identity are rechecked after the wait. Background locking remains active. Regression tests cover both the successful resume ordering and cancellation/key revocation on actual backgrounding. A separate status correction keeps configured fingerprint controls visible during temporary sensor unavailability and preserves that choice when saving device access.

## User steps

1. Install 1.0.33 as **Update**, without uninstalling or clearing data. On the connected phone this is done during verification.
2. If fingerprint setup already succeeded on 1.0.32, use **Use fingerprint** directly. Otherwise open the note with its working PIN. Use **… → PIN & fingerprint**, enter/confirm your PIN yourself, enable **Fingerprint unlock**, and complete the system fingerprint prompt.
3. Return Home, open the same locked note, choose **Use fingerprint**, and scan again. A failed earlier setup did not enable fingerprint; this successful setup is needed once.
4. If Android temporarily locks biometrics after failed scans, use PIN until it is available again. Changed biometric enrollment may require enabling fingerprint again after PIN unlock. No Firebase Console, SHA, permissions, Google sign-out or code edit is needed. Existing verified recovery backup does not need to be uploaded again for changing device access.

## Validation

Native tests exercise the corrected initialization/update order using an explicitly synthetic authentication gate with real JVM AES-GCM, reproduce the original cached pre-auth update failure, reject unauthenticated use and changed scope, and confirm rollback preserves a working PIN when biometric setup fails. These are not a hardware authentication emulator. Existing PIN, encryption, strong-key-policy and recovery tests also run. A Dart test checks that only recognized diagnostic codes reach the UI. Full results and actual phone setup/unlock outcome are recorded in [VALIDATION.md](VALIDATION.md) when verification finishes.


## Phone outcome

Installed final 1.0.33 as an in-place update on the connected Samsung SM-S711B. The user confirmed fingerprint setup and subsequent fingerprint note unlocking both work. PIN and Synced state were already confirmed by the user before this fix. No secret input or note editing was performed by the agent. This validates those phone actions, not Google reinstall/recovery or an independent security audit. Full results: 331 Flutter tests / 90 golden comparisons, clean analysis, 30 native tests; preceding 26 Firestore emulator checks remain applicable.
