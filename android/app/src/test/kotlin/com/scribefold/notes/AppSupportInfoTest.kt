package com.scribefold.notes

import android.content.pm.PackageInfo
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
class AppSupportInfoTest {
    @Test @Config(sdk = [34], manifest = Config.NONE)
    fun reportsInstalledVersionUsingAFixedNonSensitiveAllowlist() {
        val context = RuntimeEnvironment.getApplication()
        val info = PackageInfo().apply { packageName = context.packageName; versionName = "9.8.7"; longVersionCode = 1234L }
        shadowOf(context.packageManager).installPackage(info)
        context.getSharedPreferences("private", 0).edit().putString("note", "private-content").putString("token", "private-token").commit()
        val report = AppSupportInfo.read(context)
        assertEquals(setOf("version", "build", "device", "android"), report.keys)
        assertEquals("9.8.7", report["version"])
        assertEquals("1234", report["build"])
        assertEquals("34", report["android"])
        assertFalse(report.toString().contains("private-"))
    }
    @Suppress("DEPRECATION")
    @Test @Config(sdk = [26], manifest = Config.NONE)
    fun supportsOlderAndroidVersionCodesWithoutNewPermissions() {
        val context = RuntimeEnvironment.getApplication()
        val info = PackageInfo().apply { packageName = context.packageName; versionName = "1.2.3"; versionCode = 42 }
        shadowOf(context.packageManager).installPackage(info)
        assertEquals("42", AppSupportInfo.read(context)["build"])
    }
}
