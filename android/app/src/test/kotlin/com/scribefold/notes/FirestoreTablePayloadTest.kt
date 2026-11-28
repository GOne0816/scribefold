package com.scribefold.notes

import com.google.firebase.firestore.UserDataReader
import com.google.firebase.firestore.model.DatabaseId
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** Uses the pinned Android Firestore SDK parser, without connecting or writing.
 * The same fixture is checked against the real Dart upload encoder. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class FirestoreTablePayloadTest {
    private fun decode(value: Any?): Any? = when (value) {
        JSONObject.NULL -> null
        is JSONObject -> value.keys().asSequence().associateWith { decode(value.get(it)) }
        is JSONArray -> (0 until value.length()).map { decode(value.get(it)) }
        else -> value
    }
    private fun fixture(): Map<String, Any?> {
        val file = listOf(File("../../test/fixtures/firestore-table-note.json"), File("test/fixtures/firestore-table-note.json"))
            .first { it.isFile }
        @Suppress("UNCHECKED_CAST")
        return decode(JSONObject(file.readText())) as Map<String, Any?>
    }
    private val reader = UserDataReader(DatabaseId.forDatabase("demo-nexa-notes", "(default)"))

    @Test fun wrappedRowsAreAcceptedByTheRealAndroidWriteParser() {
        assertNotNull(reader.parseSetData(fixture()))
    }
    @Test fun originalRowsReproduceTheNativeNestedArrayRejection() {
        val note = fixture().toMutableMap()
        @Suppress("UNCHECKED_CAST")
        val block = ((note["blocks"] as List<*>).single() as Map<String, Any?>).toMutableMap()
        @Suppress("UNCHECKED_CAST")
        val table = (block["table"] as Map<String, Any?>).toMutableMap()
        table["rows"] = (table["rows"] as List<*>).map { (it as Map<*, *>)["cells"] }
        block["table"] = table
        note["blocks"] = listOf(block)
        val error = assertThrows(IllegalArgumentException::class.java) { reader.parseSetData(note) }
        assertTrue(error.message.orEmpty().contains("Nested arrays are not supported"))
    }
}
