package com.scribefold.notes

import android.app.Activity
import android.content.SharedPreferences
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import org.json.JSONObject
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Fixed diagnostics only: never expose provider messages, key aliases or data. */
class VaultBiometricCancelled : IllegalStateException()

object VaultAccessErrors {
    fun code(error: Throwable?): String = when (error) {
        is VaultBiometricCancelled -> "cancelled"
        is android.security.keystore.KeyPermanentlyInvalidatedException -> "biometric_key_invalidated"
        is android.security.keystore.UserNotAuthenticatedException -> "biometric_auth_required"
        is javax.crypto.AEADBadTagException -> "biometric_integrity"
        is java.security.InvalidKeyException -> "biometric_key_unavailable"
        is javax.crypto.IllegalBlockSizeException -> "biometric_cipher_failed"
        is IllegalArgumentException -> "biometric_invalid_state"
        is IllegalStateException -> "biometric_unavailable"
        else -> "biometric_failed"
    }
    fun report(stage: String, error: Throwable?) {
        // Callers supply fixed stage constants. Do not attach the throwable.
        Log.w("NexaVault", "$stage:${code(error)}")
    }
}

interface DeviceKeys {
    fun create(alias: String, biometric: Boolean): SecretKey
    fun get(alias: String): SecretKey
    fun delete(alias: String)
}
class AndroidDeviceKeys : DeviceKeys {
    private fun store() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    override fun get(alias: String) = requireNotNull(store().getKey(alias, null) as? SecretKey)
    fun specification(alias: String, biometric: Boolean): KeyGenParameterSpec {
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256).setRandomizedEncryptionRequired(true)
        if (biometric) {
            spec.setUserAuthenticationRequired(true)
            if (Build.VERSION.SDK_INT >= 30) spec.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
            else spec.setUserAuthenticationValidityDurationSeconds(-1)
            spec.setInvalidatedByBiometricEnrollment(true)
        }
        return spec.build()
    }
    override fun create(alias: String, biometric: Boolean): SecretKey {
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(specification(alias,biometric)); generateKey()
        }
    }
    override fun delete(alias: String) { store().deleteEntry(alias) }
}

/** Device-only convenience access. Neither PIN wrappers nor biometric keys sync. */
class VaultDeviceAccess(private val activity: Activity, private val deviceKeys: DeviceKeys = AndroidDeviceKeys()) {
    private val prefs = activity.getSharedPreferences("vault_device_access", Activity.MODE_PRIVATE)
    private var prompt: BiometricPrompt? = null
    private fun id(scope: String) = MessageDigest.getInstance("SHA-256").digest(scope.toByteArray()).joinToString("") { "%02x".format(it) }
    fun available() = activity is FragmentActivity && BiometricManager.from(activity).canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS
    private fun entry(scope: String) = prefs.getString(id(scope), null)?.let { JSONObject(it) }
    fun status(scope: String): Map<String, Boolean> {
        val saved = entry(scope)
        val configured = saved?.has("bio") == true
        val ready = available()
        // Configuration survives a busy/temporarily locked sensor. Hiding the
        // unlock button here made a successfully configured note look PIN-only.
        if (configured && !ready) Log.i("NexaVault", "biometric.configured.temporarily-unavailable")
        return mapOf("pin" to (saved != null), "biometric" to configured, "available" to ready)
    }
    private fun encode(bytes: ByteArray) = Base64.encodeToString(bytes, Base64.NO_WRAP)
    private fun decode(value: String) = Base64.decode(value, Base64.NO_WRAP)
    private fun cipher(mode: Int, alias: String, scope: String, nonce: ByteArray? = null): Cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
        if (nonce == null) init(mode, deviceKeys.get(alias)) else init(mode, deviceKeys.get(alias), GCMParameterSpec(128, nonce))
        updateAAD(scope.toByteArray())
    }
    private fun wrap(alias: String, scope: String, bytes: ByteArray): ByteArray {
        val cipher = cipher(Cipher.ENCRYPT_MODE, alias, scope)
        return cipher.iv + cipher.doFinal(bytes)
    }
    private fun unwrap(alias: String, scope: String, packet: ByteArray): ByteArray {
        require(packet.size >= 28)
        return cipher(Cipher.DECRYPT_MODE, alias, scope, packet.copyOfRange(0,12)).doFinal(packet.copyOfRange(12,packet.size))
    }
    // Native worker only; persistent, bounded retries. No destructive wipe.
    fun pin(scope: String, pin: String): ByteArray {
        require(pin.matches(Regex("[0-9]{4}")))
        val saved = requireNotNull(entry(scope))
        val attempts = PinAttempts(prefs, id(scope))
        attempts.check()
        attempts.failed() // Commit before doing any key work, including process death.
        val salt = decode(saved.getString("salt"))
        val wrappingKey = VaultCipher.derive(pin.toByteArray(), salt)
        try {
            val inner = unwrap(saved.getString("pinAlias"), scope, decode(saved.getString("pin")))
            val raw = try { VaultCipher.decrypt(wrappingKey, scope.toByteArray(), inner) } finally { inner.fill(0) }
            require(raw.size == 32)
            try { attempts.reset(); return raw } catch (error: Throwable) { raw.fill(0); throw error }
        } finally { wrappingKey.fill(0) }
    }
    fun configure(scope: String, pin: String, raw: ByteArray, useBiometric: Boolean, done: (Throwable?) -> Unit) {
        require(pin.matches(Regex("[0-9]{4}")) && raw.size == 32)
        val prefix = "nexa.access.${id(scope)}.${UUID.randomUUID()}"
        val alias = "$prefix.pin"
        val bioAlias = "$prefix.bio"
        val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
        val wrappingKey = VaultCipher.derive(pin.toByteArray(), salt)
        val saved = JSONObject()
        try {
            deviceKeys.create(alias, false)
            val inner = VaultCipher.encrypt(wrappingKey, scope.toByteArray(), raw)
            try { saved.put("pin", encode(wrap(alias, scope, inner))) } finally { inner.fill(0) }
            saved.put("salt", encode(salt)).put("pinAlias", alias)
        } catch (error: Throwable) { deleteAlias(alias); raw.fill(0); done(error); return }
        finally { wrappingKey.fill(0) }
        fun finish(error: Throwable?) {
            try {
                if (error != null) throw error
                val old = entry(scope)
                check(prefs.edit().putString(id(scope), saved.toString())
                    .remove("${id(scope)}.failures").remove("${id(scope)}.until").commit())
                old?.optString("pinAlias")?.let { deleteAlias(it) }
                old?.optString("bioAlias")?.let { deleteAlias(it) }
                done(null)
            } catch (failure: Throwable) { VaultAccessErrors.report("configure", failure); deleteAlias(alias); deleteAlias(bioAlias); done(failure) }
            finally { raw.fill(0) }
        }
        if (!useBiometric) { finish(null); return }
        if (!available()) { finish(IllegalStateException("Strong fingerprint/biometric is unavailable.")); return }
        try {
            deviceKeys.create(bioAlias, true)
            val cipher = VaultBiometricCipher.prepare(Cipher.ENCRYPT_MODE, deviceKeys.get(bioAlias))
            authenticate(cipher, "Enable fingerprint unlock", { authorized ->
                try {
                    saved.put("bio", encode(authorized.iv + VaultBiometricCipher.finish(authorized, scope, raw))).put("bioAlias", bioAlias)
                    finish(null)
                } catch (error: Throwable) { finish(error) }
            }, { finish(it) })
        } catch (error: Throwable) { finish(error) }
    }
    fun biometric(scope: String, done: (ByteArray?, Throwable?) -> Unit) {
        try {
            val saved = requireNotNull(entry(scope))
            val packet = decode(saved.getString("bio"))
            val cipher = VaultBiometricCipher.prepare(Cipher.DECRYPT_MODE, deviceKeys.get(saved.getString("bioAlias")), packet.copyOfRange(0,12))
            authenticate(cipher, "Unlock Nexa note", { authorized ->
                try { val raw = VaultBiometricCipher.finish(authorized, scope, packet.copyOfRange(12,packet.size)); done(raw, null) }
                catch (error: Throwable) { VaultAccessErrors.report("biometric.decrypt", error); done(null,error) }
            }, { VaultAccessErrors.report("biometric.prompt", it); done(null,it) })
        } catch (error: Throwable) { VaultAccessErrors.report("biometric.prepare", error); done(null,error) }
    }
    private fun authenticate(cipher: Cipher, title: String, success: (Cipher) -> Unit, failure: (Throwable) -> Unit) {
        activity.runOnUiThread {
            if (prompt != null || activity !is FragmentActivity) { failure(IllegalStateException("Biometric unavailable")); return@runOnUiThread }
            val value = BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), object: BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    prompt = null
                    val authorized = result.cryptoObject?.cipher
                    if (authorized == null) failure(IllegalStateException("Missing authenticated cipher")) else success(authorized)
                }
                override fun onAuthenticationError(code: Int, message: CharSequence) {
                    prompt = null
                    failure(if (code == BiometricPrompt.ERROR_NEGATIVE_BUTTON || code == BiometricPrompt.ERROR_USER_CANCELED || code == BiometricPrompt.ERROR_CANCELED) VaultBiometricCancelled() else IllegalStateException("Fingerprint unavailable. Use PIN or Google recovery."))
                }
            })
            prompt = value
            value.authenticate(BiometricPrompt.PromptInfo.Builder().setTitle(title)
                .setSubtitle("Use your enrolled strong biometric")
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .setNegativeButtonText(if (title.startsWith("Unlock")) "Use PIN" else "Cancel").build(), BiometricPrompt.CryptoObject(cipher))
        }
    }
    private fun deleteAlias(alias: String) { if (alias.isNotEmpty()) try { deviceKeys.delete(alias) } catch (_: Exception) {} }
    fun forget(scope: String) {
        val saved = entry(scope)
        check(prefs.edit().remove(id(scope)).commit())
        saved?.optString("pinAlias")?.let { deleteAlias(it) }
        saved?.optString("bioAlias")?.let { deleteAlias(it) }
        PinAttempts(prefs,id(scope)).reset()
    }
    fun close() { activity.runOnUiThread { prompt?.cancelAuthentication(); prompt = null } }
}

/** App-level retry throttling complements device-bound, non-exportable wrapping. */
class PinAttempts(private val prefs: SharedPreferences, private val id: String, private val now: () -> Long = System::currentTimeMillis) {
    fun check() { check(now() >= prefs.getLong("$id.until",0)) { "Too many attempts. Wait before retrying, or use Google recovery." } }
    fun failed() {
        val count = (prefs.getInt("$id.failures",0) + 1).coerceAtMost(100)
        val delay = if (count < 5) 0L else (30_000L * (1L shl ((count-5).coerceAtMost(7)))).coerceAtMost(3_600_000L)
        check(prefs.edit().putInt("$id.failures",count).putLong("$id.until",now()+delay).commit())
    }
    fun reset() { check(prefs.edit().remove("$id.failures").remove("$id.until").commit()) }
}
