package com.scribefold.notes

import android.content.Context
import android.content.Intent
import android.net.Uri
import java.io.File

/** Export an app-managed JPEG to the single destination the user chose. */
object NoteImageExport {
    fun source(context: Context, path: String): File {
        val file = File(path).canonicalFile
        val root = context.dataDir.canonicalPath + File.separator
        require(file.path.startsWith(root) && file.isFile)
        require(Regex("^[a-f0-9]{64}\\.jpg$").matches(file.name))
        require(file.length() in 3L..614400L)
        file.inputStream().use {
            require(it.read() == 0xff && it.read() == 0xd8 && it.read() == 0xff)
        }
        return file
    }
    fun intent(file: File, name: String): Intent {
        require(name == "Nexa-Image-${file.nameWithoutExtension.take(12)}.jpg")
        return Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/jpeg"
            putExtra(Intent.EXTRA_TITLE, name)
        }
    }
    fun copy(context: Context, file: File, destination: Uri) {
        require(destination.scheme == "content")
        val verified = source(context, file.path)
        val output = requireNotNull(context.contentResolver.openOutputStream(destination, "w"))
        output.use { sink -> verified.inputStream().use { it.copyTo(sink) } }
    }
}
