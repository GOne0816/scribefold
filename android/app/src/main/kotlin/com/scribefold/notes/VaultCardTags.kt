package com.scribefold.notes

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Card tags are display metadata kept on this device, separate from note sync.
 * A non-exportable Android Keystore key protects the stored records. */
internal class VaultCardTags(context: Context) {
    private val preferences = context.getSharedPreferences("vault_card_tags", Context.MODE_PRIVATE)
    private val alias = "scribefold.card-tags.v1"
    private val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun digest(value: String) = MessageDigest.getInstance("SHA-256")
        .digest(value.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }

    private fun prefix(owner: String) = digest(owner) + "."
    private fun entry(owner: String, noteId: String) = prefix(owner) + digest(noteId)
    private fun existingKey() = store.getKey(alias, null) as? SecretKey

    private fun key(): SecretKey = existingKey()
        ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build())
            generateKey()
        }

    fun read(owner: String): Map<String, List<String>> {
        val key = existingKey() ?: return emptyMap()
        val prefix = prefix(owner)
        return buildMap {
            for ((entry, value) in preferences.all) {
                if (!entry.startsWith(prefix) || value !is String) continue
                try {
                    val bytes = Base64.decode(value, Base64.NO_WRAP)
                    val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
                        init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
                        updateAAD(entry.toByteArray(Charsets.UTF_8))
                    }
                    val clear = cipher.doFinal(bytes, 12, bytes.size - 12)
                    try {
                        val record = JSONArray(String(clear, Charsets.UTF_8))
                        val id = record.getString(0)
                        if (entry == entry(owner, id)) {
                            put(id, (1 until record.length()).map(record::getString))
                        }
                    } finally { clear.fill(0) }
                } catch (_: Exception) {
                    // A stale or damaged cache entry never affects other cards.
                }
            }
        }
    }

    fun save(owner: String, noteId: String, body: String, labels: List<String>) {
        if (labels.isEmpty()) { forget(owner, noteId); return }
        val entry = entry(owner, noteId)
        val record = JSONArray().put(noteId).put(body)
        for (label in labels) record.put(label)
        val clear = record.toString().toByteArray(Charsets.UTF_8)
        val packet = try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(Cipher.ENCRYPT_MODE, key())
                updateAAD(entry.toByteArray(Charsets.UTF_8))
            }
            cipher.iv + cipher.doFinal(clear)
        } finally { clear.fill(0) }
        check(preferences.edit().putString(entry, Base64.encodeToString(packet, Base64.NO_WRAP)).commit())
    }

    fun forget(owner: String, noteId: String) {
        val entry = entry(owner, noteId)
        if (preferences.contains(entry)) check(preferences.edit().remove(entry).commit())
    }
}
