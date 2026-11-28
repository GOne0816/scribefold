package com.scribefold.notes

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.math.max
import kotlin.math.roundToInt

/** User-selected photos only: no photo-library/storage permission. */
class NoteImages(private val activity: Activity) {
    companion object { const val REQUEST = 7401; const val SAVE_REQUEST = 7402 }
    private var pending: MethodChannel.Result? = null
    private data class Save(val source: File, val result: MethodChannel.Result)
    private var saving: Save? = null
    private val worker = Executors.newSingleThreadExecutor()

    fun pick(result: MethodChannel.Result, source: String = "gallery") {
        if (pending != null) { result.error("busy", "An image picker is already open.", null); return }
        pending = result
        try {
            activity.startActivityForResult(NoteImagePicker.intent(activity, source), REQUEST)
        } catch (_: ActivityNotFoundException) {
            pending = null
            if (source == "googlePhotos") {
                result.error("photos_unavailable", "Google Photos is not available. Choose Gallery or Files instead.", null)
            } else {
                result.error("picker", "No image picker is available. Try another source.", null)
            }
        } catch (_: Exception) {
            pending = null
            result.error("picker", "Could not open the image picker.", null)
        }
    }
    fun receive(code: Int, data: Intent?) {
        val result = pending ?: return
        if (code != Activity.RESULT_OK || data?.data == null) {
            pending = null; result.success(null); return
        }
        val uri = data.data!!
        worker.execute {
            try {
                val image = ImageOptimizer.read(activity, uri)
                activity.runOnUiThread {
                    if (pending === result) { pending = null; result.success(image) }
                }
            } catch (_: Throwable) {
                activity.runOnUiThread {
                    if (pending === result) {
                        pending = null
                        result.error("image", "Could not read this image. Try a JPG, PNG or a smaller image.", null)
                    }
                }
            }
        }
    }
    fun save(source: String, name: String, result: MethodChannel.Result) {
        if (saving != null) { result.error("busy", "An image save is already open.", null); return }
        try {
            val file = NoteImageExport.source(activity, source)
            val intent = NoteImageExport.intent(file, name)
            saving = Save(file, result)
            activity.startActivityForResult(intent, SAVE_REQUEST)
        } catch (_: Exception) {
            saving = null
            result.error("save", "Could not open the save destination.", null)
        }
    }
    fun receiveSave(code: Int, data: Intent?) {
        val task = saving ?: return
        if (code != Activity.RESULT_OK || data?.data == null) {
            saving = null; task.result.success(false); return
        }
        val uri = data.data!!
        worker.execute {
            try {
                NoteImageExport.copy(activity, task.source, uri)
                activity.runOnUiThread {
                    if (saving === task) { saving = null; task.result.success(true) }
                }
            } catch (_: Exception) {
                // ACTION_CREATE_DOCUMENT creates a new file, never overwrites.
                // Avoid leaving a partial copy when the write fails.
                runCatching { activity.contentResolver.delete(uri, null, null) }
                activity.runOnUiThread {
                    if (saving === task) {
                        saving = null
                        task.result.error("save", "Could not save image. Check free storage and try again.", null)
                    }
                }
            }
        }
    }
    fun exportArchive(markdown: String, output: String, images: Map<String, String>, result: MethodChannel.Result) {
        worker.execute {
            try {
                ImageArchive.write(activity, markdown, File(output), images)
                activity.runOnUiThread { result.success(output) }
            } catch (_: Exception) {
                activity.runOnUiThread { result.error("export", "Could not export images. Check free storage and retry.", null) }
            }
        }
    }
    fun close() {
        pending?.error("cancelled", "Image selection was interrupted. Please try again.", null)
        pending = null
        saving?.result?.error("cancelled", "Image save was interrupted. Please try again.", null)
        saving = null
        worker.shutdown()
    }
}

object NoteImagePicker {
    fun intent(context: Context, source: String): Intent = when (source) {
        // AndroidX selects the system/OEM photo picker and falls back to Files
        // on older devices. Its result still uses our existing import pipeline.
        "gallery" -> ActivityResultContracts.PickVisualMedia().createIntent(
            context,
            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
        )
        "googlePhotos" -> Intent(Intent.ACTION_GET_CONTENT).apply {
            type = "image/*"
            setPackage("com.google.android.apps.photos")
            addCategory(Intent.CATEGORY_OPENABLE)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        "files" -> Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            type = "image/*"
            addCategory(Intent.CATEGORY_OPENABLE)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        else -> throw IllegalArgumentException("Unknown image source")
    }
}

object ImageOptimizer {
    fun read(context: Context, uri: Uri): Map<String, Any> {
        val resolver = context.contentResolver
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri).use { BitmapFactory.decodeStream(it, null, bounds) }
        require(bounds.outWidth > 0 && bounds.outHeight > 0)
        var sample = 1
        while (max(bounds.outWidth / sample, bounds.outHeight / sample) > 2048) sample *= 2
        val decoded = resolver.openInputStream(uri).use {
            BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
        } ?: error("Unsupported image")
        val orientation = try {
            resolver.openInputStream(uri).use { stream ->
                ExifInterface(requireNotNull(stream)).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
            }
        } catch (_: Exception) { ExifInterface.ORIENTATION_NORMAL }
        return encode(decoded, orientation)
    }
    fun encode(input: Bitmap, orientation: Int = ExifInterface.ORIENTATION_NORMAL): Map<String, Any> {
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> { matrix.setRotate(90f); matrix.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> { matrix.setRotate(-90f); matrix.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.setRotate(-90f)
        }
        var bitmap = Bitmap.createBitmap(input, 0, 0, input.width, input.height, matrix, true)
        if (bitmap !== input) input.recycle()
        val scale = minOf(1.0, 1920.0 / max(bitmap.width, bitmap.height))
        if (scale < 1) {
            val resized = Bitmap.createScaledBitmap(bitmap, max(1, (bitmap.width * scale).roundToInt()), max(1, (bitmap.height * scale).roundToInt()), true)
            if (resized !== bitmap) bitmap.recycle()
            bitmap = resized
        }
        // JPEG has no alpha. Composite transparent PNGs over white explicitly.
        val opaque = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
        Canvas(opaque).apply { drawColor(Color.WHITE); drawBitmap(bitmap, 0f, 0f, null) }
        bitmap.recycle(); bitmap = opaque
        var quality = 88
        try {
            while (true) {
                val stream = ByteArrayOutputStream()
                check(bitmap.compress(Bitmap.CompressFormat.JPEG, quality, stream))
                val bytes = stream.toByteArray()
                if (bytes.size <= 614400) return mapOf("bytes" to bytes, "width" to bitmap.width, "height" to bitmap.height)
                if (quality > 64) { quality -= 8; continue }
                val resized = Bitmap.createScaledBitmap(bitmap, max(1, (bitmap.width * .8).roundToInt()), max(1, (bitmap.height * .8).roundToInt()), true)
                check(resized !== bitmap)
                bitmap.recycle(); bitmap = resized; quality = 82
            }
        } finally { bitmap.recycle() }
    }
}

/** A portable Markdown + images ZIP, without adding a new app dependency. */
object ImageArchive {
    fun write(context: Context, markdown: String, output: File, images: Map<String, String>) {
        val root = context.dataDir.canonicalPath + File.separator
        require(output.canonicalPath.startsWith(root))
        try {
            ZipOutputStream(output.outputStream().buffered()).use { zip ->
                zip.putNextEntry(ZipEntry("Scribefold.md")); zip.write(markdown.toByteArray(Charsets.UTF_8)); zip.closeEntry()
                for ((id, path) in images) {
                    require(Regex("^[a-f0-9]{64}$").matches(id))
                    val file = File(path)
                    require(file.canonicalPath.startsWith(root))
                    zip.putNextEntry(ZipEntry("images/$id.jpg"))
                    file.inputStream().use { it.copyTo(zip) }; zip.closeEntry()
                }
            }
        } catch (error: Exception) { output.delete(); throw error }
    }
}
