package com.scribefold.notes

import android.content.ClipboardManager
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class NoteClipboardTest {
    @Test fun credentialsPreserveExactValueAndAreMarkedBeforeCopying() {
        val context = RuntimeEnvironment.getApplication()
        NoteClipboard.copySensitive(context, " sample-only: =  ")
        val clip = context.getSystemService(ClipboardManager::class.java).primaryClip!!
        assertEquals(" sample-only: =  ", clip.getItemAt(0).text.toString())
        assertEquals("Scribefold", clip.description.label.toString())
        assertTrue(clip.description.extras!!.getBoolean("android.content.extra.IS_SENSITIVE"))
    }
}
