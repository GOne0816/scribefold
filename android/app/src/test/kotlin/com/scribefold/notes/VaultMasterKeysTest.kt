package com.scribefold.notes

import android.app.Activity
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[34], manifest=Config.NONE)
class VaultMasterKeysTest {
    private fun prefs() = Robolectric.buildActivity(Activity::class.java).setup().get()
        .getSharedPreferences("master-fixture", Activity.MODE_PRIVATE)
    @Test fun oneMasterWrapsIndependentKeysAndPersistsOnlyCiphertext() {
        val prefs = prefs(); val store = VaultMasterKeys(prefs)
        val master = ByteArray(32) { (it + 1).toByte() }
        val one = ByteArray(32) { (it + 40).toByte() }
        val two = ByteArray(32) { (it + 80).toByte() }
        store.wrap(master, "owner/note-one/epoch", one)
        store.wrap(master, "owner/note-two/epoch", two)
        assertArrayEquals(one, VaultMasterKeys(prefs).unwrap(master, "owner/note-one/epoch"))
        assertArrayEquals(two, store.unwrap(master, "owner/note-two/epoch"))
        for (key in listOf(master, one, two)) assertFalse(prefs.all.toString().contains(android.util.Base64.encodeToString(key, android.util.Base64.NO_WRAP)))
    }
    @Test fun migrationVerificationIsBoundToMasterKeyAndAccount() {
        val store = VaultMasterKeys(prefs()); val master = ByteArray(32) { 3 }
        assertFalse(store.recoveryVerified(master, "owner"))
        store.verifyRecovery(master, "owner")
        assertTrue(store.recoveryVerified(master, "owner"))
        assertFalse(store.recoveryVerified(master, "other-owner"))
        assertFalse(store.recoveryVerified(ByteArray(32) { 4 }, "owner"))
    }
    @Test fun wrongAccountNoteEpochOrMasterCannotUnwrap() {
        val store = VaultMasterKeys(prefs()); val master = ByteArray(32) { 3 }
        store.wrap(master, "owner/note/epoch", ByteArray(32) { 9 })
        for (scope in listOf("other/note/epoch", "owner/other/epoch", "owner/note/new-epoch")) {
            try { store.unwrap(master, scope); fail("Scope mismatch accepted") } catch (_: MasterNoteMissing) {}
        }
        try { store.unwrap(ByteArray(32) { 4 }, "owner/note/epoch"); fail("Wrong master accepted") } catch (_: MasterNoteMissing) {}
    }
    @Test fun googleResetCanReplaceOneWrapperWithoutDestroyingOtherRecords() {
        val store = VaultMasterKeys(prefs()); val old = ByteArray(32) { 3 }; val reset = ByteArray(32) { 4 }
        val one = ByteArray(32) { 5 }; val two = ByteArray(32) { 6 }
        store.wrap(old, "one", one); store.wrap(old, "two", two)
        store.wrap(reset, "one", one)
        assertArrayEquals(one, store.unwrap(reset, "one"))
        assertArrayEquals(two, store.unwrap(old, "two"))
        store.forget("one")
        try { store.unwrap(reset, "one"); fail("Removed wrapper accessible") } catch (_: MasterNoteMissing) {}
        assertArrayEquals(two, store.unwrap(old, "two"))
    }
}
