package com.scribefold.notes

import android.content.SharedPreferences
import android.util.Base64
import java.security.MessageDigest

class MasterNoteMissing : IllegalStateException()

/** Only encrypted DEK wrappers persist here. The master key itself is protected
 * by VaultDeviceAccess's device-bound PIN / per-use strong-biometric wrappers.
 * Scope binds each wrapper to its account, note and encryption epoch. */
class VaultMasterKeys(private val prefs: SharedPreferences) {
    private fun id(scope: String) = MessageDigest.getInstance("SHA-256")
        .digest(scope.toByteArray()).joinToString("") { "%02x".format(it) }
    fun wrap(master: ByteArray, scope: String, dataKey: ByteArray) {
        require(master.size == 32 && dataKey.size == 32)
        val packet = VaultCipher.encrypt(master, scope.toByteArray(), dataKey)
        check(prefs.edit().putString(id(scope), Base64.encodeToString(packet, Base64.NO_WRAP)).commit())
    }
    fun unwrap(master: ByteArray, scope: String): ByteArray {
        val packet = prefs.getString(id(scope), null) ?: throw MasterNoteMissing()
        // Resetting the master PIN through Google creates a new master key.
        // Old wrappers stay encrypted until that note is recovered and rebound.
        val raw = try {
            VaultCipher.decrypt(master, scope.toByteArray(), Base64.decode(packet, Base64.NO_WRAP))
        } catch (_: javax.crypto.AEADBadTagException) { throw MasterNoteMissing() }
          catch (_: IllegalArgumentException) { throw MasterNoteMissing() }
        require(raw.size == 32)
        return raw
    }
    fun recoveryVerified(master: ByteArray, owner: String): Boolean =
        prefs.getString("verified.${id(owner)}", null) == id(Base64.encodeToString(master, Base64.NO_WRAP))
    fun verifyRecovery(master: ByteArray, owner: String) {
        require(master.size == 32)
        check(prefs.edit().putString("verified.${id(owner)}", id(Base64.encodeToString(master, Base64.NO_WRAP))).commit())
    }
    fun forget(scope: String) { check(prefs.edit().remove(id(scope)).commit()) }
}
