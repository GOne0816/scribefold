package com.scribefold.notes

import android.content.Context
import android.os.Build

/** Fixed allowlist: no account, Android ID, file paths, note data or logs. */
object AppSupportInfo {
    @Suppress("DEPRECATION")
    fun read(context: Context): Map<String, String> {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
        return mapOf(
            "version" to (info.versionName ?: "Unavailable"),
            "build" to code.toString(),
            "device" to "${Build.MANUFACTURER} ${Build.MODEL}".take(80),
            "android" to Build.VERSION.SDK_INT.toString()
        )
    }
}
