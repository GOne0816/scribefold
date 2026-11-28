package com.scribefold.notes

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.ByteArrayOutputStream
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class NoteImageExportTest {
    private val context get() = RuntimeEnvironment.getApplication()
    private val id = "b".repeat(64)
    private val name = "Nexa-Image-${id.take(12)}.jpg"
    private val bytes = byteArrayOf(0xff.toByte(), 0xd8.toByte(), 0xff.toByte(), 1, 2, 3)
    private fun photo() = File(context.filesDir, "$id.jpg").apply { writeBytes(bytes) }
    private fun rejected(action: () -> Unit) {
        try { action(); fail("Unsafe export accepted") } catch (_: IllegalArgumentException) { }
    }
    private class Result : MethodChannel.Result {
        var value: Any? = null
        var error: String? = null
        override fun success(result: Any?) { value = result }
        override fun error(code: String, message: String?, details: Any?) { error = code }
        override fun notImplemented() { fail("Not implemented") }
    }
    @Test fun privateSourceAndSingleDestinationAreValidated() {
        val file = photo()
        assertEquals(file.canonicalFile, NoteImageExport.source(context, file.path))
        rejected { NoteImageExport.source(context, "/etc/hosts") }
        rejected { NoteImageExport.source(context, File(context.filesDir, "bad.jpg").apply { writeBytes(bytes) }.path) }
        file.writeBytes(byteArrayOf(1, 2, 3))
        rejected { NoteImageExport.source(context, file.path) }
        file.writeBytes(ByteArray(614401))
        rejected { NoteImageExport.source(context, file.path) }
        photo()
        rejected { NoteImageExport.intent(file, "../other.jpg") }
        rejected { NoteImageExport.copy(context, file, Uri.parse("file:///tmp/other.jpg")) }
        val intent = NoteImageExport.intent(file, name)
        assertEquals(Intent.ACTION_CREATE_DOCUMENT, intent.action)
        assertEquals("image/jpeg", intent.type)
        assertTrue(intent.hasCategory(Intent.CATEGORY_OPENABLE))
        assertEquals(name, intent.getStringExtra(Intent.EXTRA_TITLE))
        val uri = Uri.parse("content://chosen/image.jpg")
        val output = ByteArrayOutputStream()
        shadowOf(context.contentResolver).registerOutputStream(uri, output)
        NoteImageExport.copy(context, file, uri)
        assertArrayEquals(bytes, output.toByteArray())
        assertArrayEquals(bytes, file.readBytes())
    }
    @Test fun pickerCancelBusyAndActivityCloseCompleteTheRightResult() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup()
        val activity = controller.get()
        val images = NoteImages(activity)
        val first = Result()
        images.save(photo().path, name, first)
        val started = shadowOf(activity).nextStartedActivityForResult
        assertEquals(NoteImages.SAVE_REQUEST, started.requestCode)
        assertEquals(Intent.ACTION_CREATE_DOCUMENT, started.intent.action)
        val second = Result()
        images.save(photo().path, name, second)
        assertEquals("busy", second.error)
        images.receiveSave(Activity.RESULT_CANCELED, null)
        assertEquals(false, first.value)
        assertNull(first.error)
        val third = Result()
        images.save(photo().path, name, third)
        images.close()
        assertEquals("cancelled", third.error)
        images.receiveSave(Activity.RESULT_OK, Intent().setData(Uri.parse("content://chosen/image.jpg")))
        assertNull(third.value)
        controller.pause().stop().destroy()
    }
    @Test fun successfulSaveCopiesOnWorkerAndCompletesOnce() {
        val controller = Robolectric.buildActivity(Activity::class.java).setup()
        val activity = controller.get()
        val images = NoteImages(activity)
        val result = Result()
        val output = ByteArrayOutputStream()
        val destination = Uri.parse("content://chosen/export.jpg")
        shadowOf(activity.contentResolver).registerOutputStream(destination, output)
        images.save(photo().path, name, result)
        images.receiveSave(Activity.RESULT_OK, Intent().setData(destination))
        val deadline = System.nanoTime() + 2_000_000_000
        while (result.value == null && result.error == null && System.nanoTime() < deadline) {
            shadowOf(Looper.getMainLooper()).idle()
            Thread.sleep(10)
        }
        assertEquals(true, result.value)
        assertNull(result.error)
        assertArrayEquals(bytes, output.toByteArray())
        images.close()
        assertNull(result.error)
        controller.pause().stop().destroy()
    }
}
