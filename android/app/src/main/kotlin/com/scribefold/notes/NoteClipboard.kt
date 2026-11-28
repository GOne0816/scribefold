package com.scribefold.notes

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.PersistableBundle

/** Mark credentials before copying so Android can hide its clipboard preview. */
object NoteClipboard {
    fun copySensitive(context: Context, text: String) {
        val clip = ClipData.newPlainText("Scribefold", text)
        clip.description.extras = PersistableBundle().apply {
            putBoolean("android.content.extra.IS_SENSITIVE", true)
        }
        context.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
    }
}
