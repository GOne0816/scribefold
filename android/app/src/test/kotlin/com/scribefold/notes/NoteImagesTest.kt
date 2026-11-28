package com.scribefold.notes

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.ExifInterface
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.util.zip.ZipFile

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NoteImagesTest {
    @Test fun jpegBoundsAndAspectRatioStayPortable() {
        val bitmap = Bitmap.createBitmap(2400, 1200, Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(Color.CYAN)
        val encoded = ImageOptimizer.encode(bitmap)
        assertEquals(1920, encoded["width"])
        assertEquals(960, encoded["height"])
        val bytes = encoded["bytes"] as ByteArray
        assertTrue(bytes.size <= 614400)
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        assertEquals(1920, decoded.width); assertEquals(960, decoded.height)
        assertTrue(Color.green(decoded.getPixel(100, 100)) > 200)
    }
    @Test fun orientationAndTransparentPngBackgroundAreHandled() {
        val bitmap = Bitmap.createBitmap(80, 40, Bitmap.Config.ARGB_8888)
        val encoded = ImageOptimizer.encode(bitmap, ExifInterface.ORIENTATION_ROTATE_90)
        assertEquals(40, encoded["width"]); assertEquals(80, encoded["height"])
        val bytes = encoded["bytes"] as ByteArray
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        val pixel = decoded.getPixel(10, 10)
        assertTrue(Color.red(pixel) > 245 && Color.green(pixel) > 245 && Color.blue(pixel) > 245)
    }
    @Test fun exportArchiveHasPortablePathsAndRejectsOutsideFiles() {
        val context = RuntimeEnvironment.getApplication()
        val id = "a".repeat(64)
        val photo = File(context.filesDir, "$id.jpg").apply { writeBytes(byteArrayOf(1, 2, 3)) }
        val output = File(context.cacheDir, "notes.zip")
        ImageArchive.write(context, "![Image](images/$id.jpg)", output, mapOf(id to photo.path))
        ZipFile(output).use {
            assertNotNull(it.getEntry("Scribefold.md"))
            assertArrayEquals(byteArrayOf(1, 2, 3), it.getInputStream(it.getEntry("images/$id.jpg")).readBytes())
        }
        try {
            ImageArchive.write(context, "test", output, mapOf("../escape" to photo.path))
            fail("Unsafe archive path accepted")
        } catch (_: IllegalArgumentException) { assertFalse(output.exists()) }
        try {
            ImageArchive.write(context, "test", File("/tmp/not-app-owned.zip"), emptyMap())
            fail("Outside destination accepted")
        } catch (_: IllegalArgumentException) { }
    }
}
