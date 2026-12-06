package com.scribefold.notes

import android.app.Activity
import android.view.WindowManager
import android.util.Base64
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.security.SecureRandom
import java.util.UUID
import java.util.concurrent.Executors
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** Password-derived, portable AES-256-GCM. No device key or password is persisted. */
class NoteVault(private val activity: Activity) {
    private val worker = Executors.newSingleThreadExecutor()
    private val access = VaultDeviceAccess(activity)
    private val recovery = VaultAccountRecovery()
    private val cardTags by lazy { VaultCardTags(activity.applicationContext) }
    private val masterNotes = VaultMasterKeys(activity.getSharedPreferences("vault_master_notes", Activity.MODE_PRIVATE))
    private val masterOwners = mutableMapOf<String, String>()
    private fun owner(call: MethodCall) = requireNotNull(call.argument<String>("owner")).also {
        require(it.length in 1..128 && it != "guest")
    }
    private fun masterScope(call: MethodCall) = "nexa:master:v1:${owner(call)}"
    private fun masterKey(call: MethodCall): ByteArray {
        val handle = requireNotNull(call.argument<String>("masterHandle"))
        require(masterOwners[handle] == owner(call))
        return requireNotNull(keys[handle])
    }
    private fun registerMaster(call: MethodCall, raw: ByteArray): Map<String, Any> {
        val value = register(raw, ByteArray(16))
        masterOwners[value["handle"] as String] = owner(call)
        return value
    }
    private val keys = mutableMapOf<String, ByteArray>() // Access only on worker.
    @Volatile private var closed = false
    private fun salt(call: MethodCall) = requireNotNull(call.argument<ByteArray>("salt")).also { require(it.size==16) }
    private fun scope(call: MethodCall): String {
        val uid=requireNotNull(call.argument<String>("owner"))
        val note=requireNotNull(call.argument<String>("noteId"))
        require(uid.length in 1..128 && note.length in 1..80)
        return "nexa:access:v1:$uid:$note:${Base64.encodeToString(salt(call),Base64.NO_WRAP)}"
    }
    private fun register(raw: ByteArray, salt: ByteArray): Map<String,Any> {
        require(raw.size==32)
        val handle=UUID.randomUUID().toString(); keys[handle]=raw
        return mapOf("handle" to handle,"salt" to salt)
    }
    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "screen") {
            if (call.argument<Boolean>("secure") == true) activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            else activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            result.success(null); return
        }
        if (closed) { result.error("closed", "Encryption session is closed.", null); return }
        worker.execute {
            try {
                if (call.method == "configureMaster") {
                    access.configure(masterScope(call), requireNotNull(call.argument<String>("pin")), masterKey(call).clone(), call.argument<Boolean>("biometric") == true) { failure ->
                        activity.runOnUiThread { if (!closed) {
                            if (failure == null) result.success(null) else result.error(VaultAccessErrors.code(failure), "Master lock was not changed. Retry with PIN. [${VaultAccessErrors.code(failure)}]", null)
                        } }
                    }
                    return@execute
                }
                if (call.method == "masterBiometric") {
                    access.biometric(masterScope(call)) { raw, failure ->
                        if (closed) { raw?.fill(0); return@biometric }
                        try { worker.execute {
                            val value = if (failure == null && raw != null) registerMaster(call, raw) else null
                            activity.runOnUiThread { if (!closed) {
                                if (value != null) result.success(value) else result.error(VaultAccessErrors.code(failure), "Fingerprint unavailable. Use your master PIN.", null)
                            } }
                        } } catch (_: java.util.concurrent.RejectedExecutionException) { raw?.fill(0) }
                    }
                    return@execute
                }
                if (call.method == "configureAccess") {
                    val raw=requireNotNull(keys[call.argument<String>("handle")]).clone()
                    access.configure(scope(call),requireNotNull(call.argument<String>("pin")),raw,call.argument<Boolean>("biometric")==true) { failure ->
                        activity.runOnUiThread { if(!closed) {
                            if(failure==null) result.success(null) else result.error(VaultAccessErrors.code(failure),"Could not configure PIN/fingerprint. Existing access is unchanged. [${VaultAccessErrors.code(failure)}]",null)
                        } }
                    }
                    return@execute
                }
                if (call.method == "biometric") {
                    access.biometric(scope(call)) { raw, failure ->
                        if(closed) { raw?.fill(0); return@biometric }
                        try { worker.execute {
                            val value=if(failure==null && raw!=null) register(raw,salt(call)) else null
                            activity.runOnUiThread { if(!closed) {
                                if(value!=null) result.success(value) else result.error(VaultAccessErrors.code(failure),"Fingerprint could not unlock this device key. Use PIN, then enable fingerprint again in PIN & fingerprint. [${VaultAccessErrors.code(failure)}]",null)
                            } }
                        } } catch (_: java.util.concurrent.RejectedExecutionException) { raw?.fill(0) }
                    }
                    return@execute
                }
                val value: Any? = when (call.method) {
                    "readCardTags" -> cardTags.read(requireNotNull(call.argument<String>("owner")))
                    "saveCardTags" -> {
                        cardTags.save(
                            requireNotNull(call.argument<String>("owner")),
                            requireNotNull(call.argument<String>("noteId")),
                            requireNotNull(call.argument<String>("body")),
                            requireNotNull(call.argument<List<String>>("labels"))
                        )
                        null
                    }
                    "forgetCardTags" -> {
                        cardTags.forget(requireNotNull(call.argument<String>("owner")), requireNotNull(call.argument<String>("noteId")))
                        null
                    }
                    "masterStatus" -> access.status(masterScope(call))
                    "createMaster" -> registerMaster(call, ByteArray(32).also { SecureRandom().nextBytes(it) })
                    "masterPin" -> registerMaster(call, access.pin(masterScope(call), requireNotNull(call.argument<String>("pin"))))
                    "wrapMasterNote" -> {
                        val handle = requireNotNull(call.argument<String>("handle"))
                        require(!masterOwners.containsKey(handle))
                        masterNotes.wrap(masterKey(call), scope(call), requireNotNull(keys[handle])); null
                    }
                    "masterRecoveryVerified" -> masterNotes.recoveryVerified(masterKey(call), owner(call))
                    "verifyMasterRecovery" -> { masterNotes.verifyRecovery(masterKey(call), owner(call)); null }
                    "openMasterNote" -> register(masterNotes.unwrap(masterKey(call), scope(call)), salt(call))
                    "forgetMasterNote" -> { masterNotes.forget(scope(call)); null }
                    "create" -> register(ByteArray(32).also { SecureRandom().nextBytes(it) },ByteArray(16).also { SecureRandom().nextBytes(it) })
                    "accessStatus" -> access.status(scope(call))
                    "pin" -> register(access.pin(scope(call),requireNotNull(call.argument<String>("pin"))),salt(call))
                    "forgetAccess" -> { access.forget(scope(call)); null }
                    "backupAccount" -> {
                        recovery.backup(requireNotNull(call.argument<String>("project")),requireNotNull(call.argument<String>("owner")),requireNotNull(call.argument<String>("noteId")),salt(call),requireNotNull(call.argument<String>("token")),requireNotNull(keys[call.argument<String>("handle")]))
                        null
                    }
                    "recoverAccount" -> register(recovery.recover(requireNotNull(call.argument<String>("project")),requireNotNull(call.argument<String>("owner")),requireNotNull(call.argument<String>("noteId")),salt(call),requireNotNull(call.argument<String>("token"))),salt(call))
                    "derive" -> {
                        val password = requireNotNull(call.argument<String>("password"))
                        require(password.isNotEmpty() && password.length <= 1024)
                        val salt = call.argument<ByteArray>("salt") ?: ByteArray(16).also { SecureRandom().nextBytes(it) }
                        require(salt.size == 16)
                        val handle = UUID.randomUUID().toString()
                        keys[handle] = VaultCipher.derive(password.toByteArray(Charsets.UTF_8), salt)
                        mapOf("handle" to handle, "salt" to salt)
                    }
                    "close" -> { masterOwners.remove(call.argument<String>("handle")); keys.remove(call.argument<String>("handle"))?.fill(0); null }
                    "encrypt", "decrypt", "sealBody", "openBody" -> {
                        val key = requireNotNull(keys[call.argument<String>("handle")])
                        val aad = requireNotNull(call.argument<String>("aad")).toByteArray(Charsets.UTF_8)
                        var bytes = requireNotNull(call.argument<ByteArray>("bytes"))
                        require(aad.size <= 512 && bytes.size <= 16777216)
                        when (call.method) {
                            "sealBody" -> {
                                val output = ByteArrayOutputStream()
                                GZIPOutputStream(output).use { it.write(bytes) }
                                bytes = output.toByteArray()
                                require(bytes.size <= 599972)
                                VaultCipher.encrypt(key, aad, bytes)
                            }
                            "openBody" -> {
                                bytes = VaultCipher.decrypt(key, aad, bytes)
                                val output = ByteArrayOutputStream()
                                GZIPInputStream(ByteArrayInputStream(bytes)).use { input ->
                                    val buffer = ByteArray(8192)
                                    while (true) {
                                        val count = input.read(buffer)
                                        if (count < 0) break
                                        require(output.size() + count <= 16777216)
                                        output.write(buffer, 0, count)
                                    }
                                }
                                output.toByteArray()
                            }
                            "decrypt" -> VaultCipher.decrypt(key, aad, bytes)
                            else -> VaultCipher.encrypt(key, aad, bytes)
                        }
                    }
                    else -> throw IllegalArgumentException("Unknown encryption action")
                }
                activity.runOnUiThread { if (!closed) result.success(value) }
            } catch (error: Exception) {
                val code = when (error) { is VaultRecoveryFailure -> error.code; is MasterNoteMissing -> "master_missing"; else -> "vault" }
                activity.runOnUiThread { if (!closed) result.error(code, if(call.method=="pin" || call.method=="masterPin") "Incorrect PIN, unavailable device key, or retry limit. Wait a moment or use Google recovery." else "Could not complete secure access. Check connection and retry.", null) }
            }
        }
    }
    fun close() {
        closed = true
        access.close()
        worker.execute { keys.values.forEach { it.fill(0) }; keys.clear(); masterOwners.clear() }
        worker.shutdown()
    }
}

object VaultCipher {
    private val random = SecureRandom()
    /** RFC 8018 PBKDF2, one SHA-256 block (256 bits). Using JCA HMAC keeps the
     * same UTF-8 result on API 24/25, before Android added the SHA256 PBE factory. */
    fun derive(password: ByteArray, salt: ByteArray, iterations: Int = 600000): ByteArray {
        require(salt.size == 16 && iterations >= 1)
        val mac = Mac.getInstance("HmacSHA256")
        try {
            mac.init(SecretKeySpec(password, "HmacSHA256"))
            var u = mac.doFinal(salt + byteArrayOf(0, 0, 0, 1))
            val key = u.clone()
            repeat(iterations - 1) {
                val next = mac.doFinal(u); u.fill(0); u = next
                for (i in key.indices) key[i] = (key[i].toInt() xor u[i].toInt()).toByte()
            }
            u.fill(0)
            return key
        } finally { password.fill(0) }
    }
    fun encrypt(key: ByteArray, aad: ByteArray, plain: ByteArray): ByteArray {
        require(key.size == 32)
        val nonce = ByteArray(12).also { random.nextBytes(it) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
        cipher.updateAAD(aad)
        return nonce + cipher.doFinal(plain)
    }
    fun decrypt(key: ByteArray, aad: ByteArray, value: ByteArray): ByteArray {
        require(key.size == 32 && value.size >= 28)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, value.copyOfRange(0, 12)))
        cipher.updateAAD(aad)
        return cipher.doFinal(value.copyOfRange(12, value.size))
    }
}
