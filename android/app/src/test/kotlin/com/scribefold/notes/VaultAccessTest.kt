package com.scribefold.notes

import android.app.Activity
import android.security.keystore.KeyProperties
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.security.SecureRandom
import javax.crypto.SecretKey
import javax.crypto.spec.SecretKeySpec

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[34],manifest=Config.NONE)
class VaultAccessTest {
    @Test fun configuredBiometricAccessIsNotHiddenWhenTheSensorIsTemporarilyUnavailable() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val scope = "status-fixture"
        val id = java.security.MessageDigest.getInstance("SHA-256").digest(scope.toByteArray())
            .joinToString("") { "%02x".format(it) }
        activity.getSharedPreferences("vault_device_access", Activity.MODE_PRIVATE).edit()
            .putString(id, JSONObject().put("bio", "synthetic-packet").toString()).commit()
        // A plain Activity cannot launch a biometric prompt, so available=false.
        // The persisted registration must still expose Use fingerprint in Dart.
        val status = VaultDeviceAccess(activity, Keys()).status(scope)
        assertEquals(true, status["pin"])
        assertEquals(true, status["biometric"])
        assertEquals(false, status["available"])
    }
    @Test fun biometricDiagnosticsNeverContainRawExceptionMessages() {
        val secret = "private-alias-pin-token"
        for ((error, expected) in listOf(
            android.security.keystore.KeyPermanentlyInvalidatedException(secret) to "biometric_key_invalidated",
            android.security.keystore.UserNotAuthenticatedException(secret) to "biometric_auth_required",
            javax.crypto.IllegalBlockSizeException(secret) to "biometric_cipher_failed",
            javax.crypto.AEADBadTagException(secret) to "biometric_integrity",
            RuntimeException(secret) to "biometric_failed"
        )) {
            assertEquals(expected, VaultAccessErrors.code(error))
            assertFalse(VaultAccessErrors.code(error).contains(secret))
        }
    }
    @Test fun failedBiometricConfigurationPreservesTheWorkingPinAndDeviceKey() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val keys = Keys()
        val access = VaultDeviceAccess(activity, keys)
        val raw = ByteArray(32) { (it + 9).toByte() }
        var error: Throwable? = null
        access.configure("rollback-scope", "2468", raw.clone(), false) { error = it }
        assertNull(error)
        val aliases = keys.entries.keys.toSet()
        // A plain Activity has no biometric prompt, producing a real failure
        // after temporary wrapping keys have been prepared.
        access.configure("rollback-scope", "8642", raw.clone(), true) { error = it }
        assertNotNull(error)
        assertEquals(aliases, keys.entries.keys)
        assertArrayEquals(raw, access.pin("rollback-scope", "2468"))
    }
    @Test fun recoveryErrorsExposeOnlyStableDiagnosticCodes() {
        for ((status,expected) in mapOf(401 to "recovery_http_401",403 to "recovery_http_403",404 to "recovery_http_404",500 to "recovery_network",429 to "recovery_network")) {
            val recovery=VaultAccountRecovery {_,_,_,_->status to null}
            try {
                recovery.backup("demo-nexa-notes","owner","note",ByteArray(16),"fixture-token-never-a-real-token",ByteArray(32))
                fail("Failed recovery was reported successful")
            } catch (error:VaultRecoveryFailure) {
                assertEquals(expected,error.code)
                assertFalse(error.message!!.contains("fixture-token"))
            }
        }
    }
    private class Keys:DeviceKeys {
        val entries=mutableMapOf<String,SecretKey>()
        override fun create(alias:String,biometric:Boolean):SecretKey = SecretKeySpec(ByteArray(32).also {SecureRandom().nextBytes(it)},"AES").also {entries[alias]=it}
        override fun get(alias:String)=requireNotNull(entries[alias])
        override fun delete(alias:String){entries.remove(alias)}
    }
    @Test fun pinWrapperIsDeviceBoundAndCanBeReconfiguredWithoutTouchingTheDataKey() {
        val activity=Robolectric.buildActivity(Activity::class.java).setup().get()
        val keys=Keys();val access=VaultDeviceAccess(activity,keys)
        val raw=ByteArray(32){(it+17).toByte()};val scope="owner/note/epoch"
        var error:Throwable?=null
        access.configure(scope,"2468",raw.clone(),false){error=it}
        assertNull(error);assertArrayEquals(raw,access.pin(scope,"2468"))
        try {access.pin(scope,"0000");fail("Wrong PIN accepted")} catch(_:Exception){}
        assertArrayEquals(raw,VaultDeviceAccess(activity,keys).pin(scope,"2468"))
        val count=keys.entries.size
        access.configure(scope,"8642",raw.clone(),false){error=it};assertNull(error)
        assertEquals(count,keys.entries.size);assertArrayEquals(raw,access.pin(scope,"8642"))
        try {access.pin(scope,"2468");fail("Old PIN accepted")} catch(_:Exception){}
        val json=activity.getSharedPreferences("vault_device_access",Activity.MODE_PRIVATE).all.toString()
        assertFalse(json.contains("8642"));assertFalse(json.contains(android.util.Base64.encodeToString(raw,android.util.Base64.NO_WRAP)))
        keys.entries.clear()
        try {access.pin(scope,"8642");fail("Missing device key silently regenerated")} catch(_:Exception){}
    }
    @Test fun nativePinThrottlePersistsAndNeverDestroysRecoveryOrData() {
        val activity=Robolectric.buildActivity(Activity::class.java).setup().get()
        val prefs=activity.getSharedPreferences("attempt-fixture",Activity.MODE_PRIVATE)
        var now=100000L
        var attempts=PinAttempts(prefs,"fixture"){now}
        repeat(5){attempts.check();attempts.failed()}
        attempts=PinAttempts(prefs,"fixture"){now}
        try {attempts.check();fail("Restart bypassed cooldown")}catch(_:IllegalStateException){}
        now+=30000;attempts.check();attempts.failed()
        now+=30000;try{attempts.check();fail("Cooldown did not increase")}catch(_:IllegalStateException){}
        now+=30000;attempts.check();attempts.reset();attempts.check()
        assertTrue(prefs.all.isEmpty())
    }
    @Test fun biometricKeyRequiresPerUseStrongAuthenticationAndEnrollmentInvalidatesIt() {
        val spec=AndroidDeviceKeys().specification("fixture",true)
        assertTrue(spec.isUserAuthenticationRequired)
        assertTrue(spec.isInvalidatedByBiometricEnrollment)
        assertEquals(0,spec.userAuthenticationValidityDurationSeconds)
        assertEquals(KeyProperties.AUTH_BIOMETRIC_STRONG,spec.userAuthenticationType)
        assertArrayEquals(arrayOf("GCM"),spec.blockModes)
        assertEquals(256,spec.keySize)
        assertFalse(AndroidDeviceKeys().specification("pin",false).isUserAuthenticationRequired)
    }
    @Test fun recoveryUsesAnImmutableOwnerAndEpochScopedRecordAndVerifiesAfterWrite() {
        val raw=ByteArray(32){it.toByte()};val salt=ByteArray(16){it.toByte()}
        var record:JSONObject?=null;val methods=mutableListOf<String>();var lastUrl=""
        val transport=VaultAccountRecovery {method,url,token,body ->
            methods.add(method);lastUrl=url
            assertEquals("fixture-token-never-a-real-token",token)
            if(method=="POST") {
                if(record==null){record=body!!.getJSONArray("writes").getJSONObject(0).getJSONObject("update");201 to record}else{409 to null}
            }else if(record==null){404 to null}else{200 to record}
        }
        transport.backup("demo-nexa-notes","owner","note",salt,"fixture-token-never-a-real-token",raw)
        assertEquals(listOf("POST","GET"),methods)
        assertTrue(lastUrl.startsWith("https://firestore.googleapis.com/v1/projects/demo-nexa-notes/"))
        assertTrue(lastUrl.contains("/users/owner/notes/note/recovery/"))
        assertFalse(lastUrl.contains("fixture-token"))
        assertArrayEquals(raw,transport.recover("demo-nexa-notes","owner","note",salt,"fixture-token-never-a-real-token"))
        transport.backup("demo-nexa-notes","owner","note",salt,"fixture-token-never-a-real-token",raw)
        try {transport.backup("demo-nexa-notes","owner","note",salt,"fixture-token-never-a-real-token",ByteArray(32));fail("Mismatched backup accepted")}catch(_:IllegalStateException){}
        try {transport.recover("demo-nexa-notes","another-owner","note",salt,"fixture-token-never-a-real-token");fail("Identity mismatch accepted")}catch(_:IllegalArgumentException){}
    }
    @Test fun deniedOrMissingGoogleBackupCannotReportSuccess() {
        val raw=ByteArray(32);val salt=ByteArray(16)
        for(status in listOf(401,403,404,500)) {
            val recovery=VaultAccountRecovery {_,_,_,_->status to null}
            try{recovery.backup("demo-nexa-notes","owner","note",salt,"fixture-token-never-a-real-token",raw);fail("Unverified backup accepted")}catch(_:IllegalStateException){}
        }
        val noReadback=VaultAccountRecovery {method,_,_,_->if(method=="POST")201 to JSONObject() else 404 to null}
        try{noReadback.backup("demo-nexa-notes","owner","note",salt,"fixture-token-never-a-real-token",raw);fail("Readback was skipped")}catch(_:IllegalStateException){}
    }
}
