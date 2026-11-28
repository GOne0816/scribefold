package com.scribefold.notes

import android.app.Activity
import android.os.Looper
import android.view.WindowManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.security.GeneralSecurityException

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class NoteVaultTest {
    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it) }
    @Test fun passwordDerivationMatchesIndependentUtf8Pbkdf2Vectors() {
        val salt = "0123456789abcdef".toByteArray()
        assertEquals("4e3b3c38918048e244271bace8d0e20fe1fd6bfe158864e804d886a23eed514e", hex(VaultCipher.derive("test note password".toByteArray(), salt)))
        assertEquals("b189e3fda603e3fd0f04ab28d4caf5cf4a332d3027f356905bd948e1d012ed06", hex(VaultCipher.derive("पासवर्ड 🙂".toByteArray(Charsets.UTF_8), salt)))
    }
    @Test fun gcmAuthenticatesNoteIdentityCiphertextAndRandomizesEveryWrite() {
        val key = ByteArray(32) { it.toByte() }
        val aad = "nexa:v1:note:body".toByteArray()
        val text = "private email and password\n🙂".toByteArray(Charsets.UTF_8)
        val first = VaultCipher.encrypt(key, aad, text)
        val second = VaultCipher.encrypt(key, aad, text)
        assertFalse(first.contentEquals(second))
        assertEquals(text.size + 28, first.size)
        assertArrayEquals(text, VaultCipher.decrypt(key, aad, first))
        for ((k, a, v) in listOf(Triple(key, "different-note".toByteArray(), first), Triple(ByteArray(32), aad, first), Triple(key, aad, first.clone().also { it[it.lastIndex] = (it.last().toInt() xor 1).toByte() }))) {
            try { VaultCipher.decrypt(k, a, v); fail("Unauthenticated content accepted") } catch (_: GeneralSecurityException) { }
        }
    }
    @Test fun gcmDecryptsIndependentPythonCryptographyFixture() {
        val packetHex = "000102030405060708090a0b026fb772a9dfe27de439e3fec38c3808fbb7ea449c1e711f570aefd57c1a73c56e62cac68f21b6219400c00d2c2fc89d63b9c42bba7323facf08b39b038eb5c4c4eab2d3ba43fd3a07c07bcb"
        val packet = packetHex.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
        assertEquals("Email: fixture@example.com\nPassword: हिन्दी 🙂", String(VaultCipher.decrypt(ByteArray(32) { it.toByte() }, "nexa:v1:interop:body".toByteArray(), packet), Charsets.UTF_8))
    }
    private class Result : MethodChannel.Result {
        var done = false
        var value: Any? = null
        var error: String? = null
        override fun success(result: Any?) { value = result; done = true }
        override fun error(code: String, message: String?, details: Any?) { error = code; done = true }
        override fun notImplemented() { fail("Not implemented") }
    }
    @Test fun masterWorkerBindsCapabilitiesToOwnerAndRevokesClosedHandles() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup()
        val vault = NoteVault(controller.get())
        fun call(method: String, args: Map<String, Any>): Result {
            val result = Result(); vault.handle(MethodCall(method, args), result)
            val deadline = System.nanoTime() + 15_000_000_000
            while (!result.done && System.nanoTime() < deadline) { shadowOf(Looper.getMainLooper()).idle(); Thread.sleep(10) }
            assertTrue("Native method did not complete", result.done); return result
        }
        val master = call("createMaster", mapOf("owner" to "owner-one")).value as Map<*, *>
        val note = call("create", emptyMap()).value as Map<*, *>
        val handle = master["handle"] as String
        val scope = mapOf("owner" to "owner-one", "noteId" to "note", "salt" to note["salt"]!!, "masterHandle" to handle)
        assertEquals("vault", call("wrapMasterNote", scope + mapOf("owner" to "owner-two", "handle" to note["handle"]!!)).error)
        assertEquals("vault", call("wrapMasterNote", scope + mapOf("masterHandle" to note["handle"]!!, "handle" to note["handle"]!!)).error)
        assertNull(call("wrapMasterNote", scope + mapOf("handle" to note["handle"]!!)).error)
        val reopened = call("openMasterNote", scope).value as Map<*, *>
        val plain = "synthetic master fixture".toByteArray()
        val args = mapOf("handle" to note["handle"]!!, "aad" to "scope", "bytes" to plain)
        val packet = call("encrypt", args).value as ByteArray
        assertArrayEquals(plain, call("decrypt", args + mapOf("handle" to reopened["handle"]!!, "bytes" to packet)).value as ByteArray)
        assertEquals("master_missing", call("openMasterNote", scope + mapOf("noteId" to "other-note")).error)
        call("close", mapOf("handle" to handle))
        assertEquals("vault", call("openMasterNote", scope).error)
        vault.close(); controller.pause().stop().destroy()
    }
    @Test fun workerRoundTripsCompressedBodyAndRevokesClosedSession() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup()
        val activity = controller.get()
        val vault = NoteVault(activity)
        fun call(method: String, args: Map<String, Any>): Result {
            val result = Result()
            vault.handle(MethodCall(method, args), result)
            val deadline = System.nanoTime() + 15_000_000_000
            while (!result.done && System.nanoTime() < deadline) { shadowOf(Looper.getMainLooper()).idle(); Thread.sleep(10) }
            assertTrue("Native method did not complete", result.done)
            return result
        }
        val key = call("derive", mapOf("password" to "a long fixture password")).value as Map<*, *>
        assertEquals(16, (key["salt"] as ByteArray).size)
        val handle = key["handle"] as String
        val plain = "{\"note\":\"secret multiline content\"}".repeat(100).toByteArray()
        val args = mapOf("handle" to handle, "aad" to "nexa:v1:abc:body", "bytes" to plain)
        val sealed = call("sealBody", args).value as ByteArray
        assertTrue(sealed.size < plain.size)
        assertArrayEquals(plain, call("openBody", args + ("bytes" to sealed)).value as ByteArray)
        assertEquals("vault", call("openBody", args + mapOf("bytes" to sealed, "aad" to "another-note")).error)
        call("screen", mapOf("secure" to true))
        assertTrue(activity.window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0)
        call("close", mapOf("handle" to handle))
        assertEquals("vault", call("openBody", args + ("bytes" to sealed)).error)
        call("screen", mapOf("secure" to false))
        assertEquals(0, activity.window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE)
        vault.close()
        controller.pause().stop().destroy()
    }
}
