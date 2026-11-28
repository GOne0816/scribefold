package com.scribefold.notes

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class NoteImagePickerTest {
    @Test fun galleryUsesSingleImagePhotoPicker() {
        val intent = NoteImagePicker.intent(RuntimeEnvironment.getApplication(), "gallery")
        assertEquals("android.provider.action.PICK_IMAGES", intent.action)
        assertEquals("image/*", intent.type)
        assertFalse(intent.getBooleanExtra(Intent.EXTRA_ALLOW_MULTIPLE, false))
    }

    @Test @Config(sdk = [28]) fun olderDevicesKeepDocumentFallback() {
        val intent = NoteImagePicker.intent(RuntimeEnvironment.getApplication(), "gallery")
        assertEquals(Intent.ACTION_OPEN_DOCUMENT, intent.action)
        assertEquals("image/*", intent.type)
    }

    @Test fun photosAndFilesAreExplicitImageOnlySources() {
        val context = RuntimeEnvironment.getApplication()
        val photos = NoteImagePicker.intent(context, "googlePhotos")
        assertEquals(Intent.ACTION_GET_CONTENT, photos.action)
        assertEquals("com.google.android.apps.photos", photos.`package`)
        assertEquals("image/*", photos.type)
        assertTrue(photos.hasCategory(Intent.CATEGORY_OPENABLE))
        val files = NoteImagePicker.intent(context, "files")
        assertEquals(Intent.ACTION_OPEN_DOCUMENT, files.action)
        assertEquals("image/*", files.type)
        assertNull(files.`package`)
        try {
            NoteImagePicker.intent(context, "arbitrary-app")
            fail("Unknown source accepted")
        } catch (_: IllegalArgumentException) { }
    }

    private class Result : MethodChannel.Result {
        var completions = 0
        var value: Any? = "pending"
        var error: String? = null
        override fun success(result: Any?) { completions++; value = result }
        override fun error(code: String, message: String?, details: Any?) { completions++; error = code }
        override fun notImplemented() { fail("Not implemented") }
    }

    @Test fun cancelClearsPendingAndDoubleLaunchIsRejected() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val images = NoteImages(activity)
        try {
            val first = Result()
            images.pick(first, "gallery")
            assertEquals(NoteImages.REQUEST, shadowOf(activity).nextStartedActivityForResult.requestCode)
            val second = Result()
            images.pick(second, "files")
            assertEquals("busy", second.error)
            images.receive(Activity.RESULT_CANCELED, null)
            assertNull(first.value)
            assertEquals(1, first.completions)
            val third = Result()
            images.pick(third, "files")
            assertNull(third.error)
            images.receive(Activity.RESULT_OK, Intent()) // A missing URI is cancellation too.
            assertNull(third.value)
            assertEquals(1, third.completions)
        } finally { images.close() }
    }
}
