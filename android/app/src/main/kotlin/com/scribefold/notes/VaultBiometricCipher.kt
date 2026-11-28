package com.scribefold.notes

import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Initialize the CryptoObject without sending AAD/data to Keystore. AAD is a
 * cryptographic update: with a per-use key it must wait for biometric success.
 * Sending it before the prompt can cache an authentication error in the cipher
 * which survives a successful scan. The original scope binding is preserved. */
object VaultBiometricCipher {
    fun prepare(mode: Int, key: SecretKey, nonce: ByteArray? = null,
                cipher: Cipher = Cipher.getInstance("AES/GCM/NoPadding")): Cipher {
        if (nonce == null) cipher.init(mode, key)
        else cipher.init(mode, key, GCMParameterSpec(128, nonce))
        return cipher
    }
    fun finish(authorized: Cipher, scope: String, bytes: ByteArray): ByteArray {
        authorized.updateAAD(scope.toByteArray(Charsets.UTF_8))
        return authorized.doFinal(bytes)
    }
}
