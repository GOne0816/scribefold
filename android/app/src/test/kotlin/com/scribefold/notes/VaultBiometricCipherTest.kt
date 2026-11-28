package com.scribefold.notes

import org.junit.Assert.*
import org.junit.Test
import java.security.AlgorithmParameters
import java.security.Key
import java.security.Provider
import java.security.SecureRandom
import java.security.spec.AlgorithmParameterSpec
import javax.crypto.Cipher
import javax.crypto.CipherSpi
import javax.crypto.IllegalBlockSizeException
import javax.crypto.spec.SecretKeySpec

/** The gate models Android Keystore's cached pre-authentication update error;
 * actual encryption/tag checking uses the JVM's real AES-GCM provider. */
class VaultBiometricCipherTest {
    private class Gate : CipherSpi() {
        val real = Cipher.getInstance("AES/GCM/NoPadding")
        var authenticated = false
        var poisoned = false
        var updates = 0
        override fun engineSetMode(mode: String) { }
        override fun engineSetPadding(padding: String) { }
        override fun engineGetBlockSize() = real.blockSize
        override fun engineGetOutputSize(inputLen: Int) = real.getOutputSize(inputLen)
        override fun engineGetIV(): ByteArray = real.iv
        override fun engineGetParameters(): AlgorithmParameters = real.parameters
        override fun engineInit(mode: Int, key: Key, random: SecureRandom?) { real.init(mode, key, random) }
        override fun engineInit(mode: Int, key: Key, params: AlgorithmParameterSpec?, random: SecureRandom?) { real.init(mode, key, params, random) }
        override fun engineInit(mode: Int, key: Key, params: AlgorithmParameters?, random: SecureRandom?) { real.init(mode, key, params, random) }
        override fun engineUpdateAAD(input: ByteArray, offset: Int, len: Int) {
            updates++
            if (!authenticated) poisoned = true else real.updateAAD(input, offset, len)
        }
        override fun engineUpdate(input: ByteArray, offset: Int, len: Int): ByteArray = real.update(input, offset, len)
        override fun engineUpdate(input: ByteArray, offset: Int, len: Int, output: ByteArray, outputOffset: Int): Int = real.update(input, offset, len, output, outputOffset)
        override fun engineDoFinal(input: ByteArray, offset: Int, len: Int): ByteArray {
            if (!authenticated || poisoned) throw IllegalBlockSizeException("Synthetic cached authentication failure")
            return real.doFinal(input, offset, len)
        }
        override fun engineDoFinal(input: ByteArray, offset: Int, len: Int, output: ByteArray, outputOffset: Int): Int {
            val result = engineDoFinal(input, offset, len)
            result.copyInto(output, outputOffset)
            return result.size
        }
    }
    private class GatedCipher(gate: Gate) : Cipher(gate, object : Provider("AuthGate", 1.0, "Test-only authentication gate") {}, "AES/GCM/NoPadding")
    private val key = SecretKeySpec(ByteArray(32) { it.toByte() }, "AES")
    private val raw = ByteArray(32) { (it + 7).toByte() }
    private val scope = "owner/note/epoch"

    @Test fun initializationDoesNotSubmitAADAndAuthenticatedWrapAndUnwrapRemainCompatible() {
        val encryptGate = Gate()
        val encrypt = VaultBiometricCipher.prepare(Cipher.ENCRYPT_MODE, key, cipher = GatedCipher(encryptGate))
        assertEquals(0, encryptGate.updates)
        val nonce = encrypt.iv
        encryptGate.authenticated = true // The system success callback.
        val packet = VaultBiometricCipher.finish(encrypt, scope, raw)
        assertEquals(1, encryptGate.updates)
        val decryptGate = Gate()
        val decrypt = VaultBiometricCipher.prepare(Cipher.DECRYPT_MODE, key, nonce, GatedCipher(decryptGate))
        assertEquals(0, decryptGate.updates)
        decryptGate.authenticated = true
        assertArrayEquals(raw, VaultBiometricCipher.finish(decrypt, scope, packet))
    }
    @Test fun oldPrePromptAADPoisonsTheOperationEvenAfterASuccessfulScan() {
        val gate = Gate()
        val cipher = VaultBiometricCipher.prepare(Cipher.ENCRYPT_MODE, key, cipher = GatedCipher(gate))
        cipher.updateAAD(scope.toByteArray()) // Original ordering.
        gate.authenticated = true
        assertThrows(IllegalBlockSizeException::class.java) { cipher.doFinal(raw) }
    }
    @Test fun authenticatedCipherStillRejectsWrongScopeAndUnauthenticatedUse() {
        val encrypt = VaultBiometricCipher.prepare(Cipher.ENCRYPT_MODE, key)
        val nonce = encrypt.iv
        val packet = VaultBiometricCipher.finish(encrypt, scope, raw)
        val decrypt = VaultBiometricCipher.prepare(Cipher.DECRYPT_MODE, key, nonce)
        assertThrows(javax.crypto.AEADBadTagException::class.java) { VaultBiometricCipher.finish(decrypt, "other-note", packet) }
        val gate = Gate()
        val gated = VaultBiometricCipher.prepare(Cipher.ENCRYPT_MODE, key, cipher = GatedCipher(gate))
        assertThrows(IllegalBlockSizeException::class.java) { VaultBiometricCipher.finish(gated, scope, raw) }
    }
}
