package com.scribefold.notes

import android.content.Intent
import android.content.SharedPreferences
import android.text.Html
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.UUID

/** Private, durable inbox. Flutter acknowledges only after its note is on disk. */
class ShareInbox(private val preferences: SharedPreferences) {
    companion object {
        private const val KEY = "pending_text_shares"

        private fun htmlFrom(intent: Intent): String? = intent.getStringExtra(Intent.EXTRA_HTML_TEXT)
            ?: if (intent.type == "text/html") intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() else null

        fun textFrom(intent: Intent): String? {
            if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
            if (intent.action != Intent.ACTION_SEND ||
                intent.type !in setOf("text/plain", "text/html", "text/markdown")) return null
            val plain = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
            val html = htmlFrom(intent)
            require(html == null || html.length <= 240_000) { "Shared text is too large." }
            val raw = plain?.takeIf { it.isNotBlank() && intent.type != "text/html" }
                ?: html?.let { Html.fromHtml(it, Html.FROM_HTML_MODE_LEGACY).toString() }
                ?: return null
            val text = raw.replace("\r\n", "\n").replace('\r', '\n')
            require(text.length <= 120_000 && text.count { it == '\n' } < 1000) {
                "Share a shorter selection of text."
            }
            return text.takeIf { it.isNotBlank() }
        }
    }

    private fun read(): MutableList<JSONObject> {
        val array = JSONArray(preferences.getString(KEY, "[]"))
        return MutableList(array.length()) { array.getJSONObject(it) }
    }

    private fun write(items: List<JSONObject>) {
        // commit, rather than apply, prevents acknowledging an unflushed queue.
        if (!preferences.edit().putString(KEY, JSONArray(items).toString()).commit()) {
            throw IOException("Could not save incoming shared text.")
        }
    }

    fun enqueue(intent: Intent): Boolean {
        val text = textFrom(intent) ?: return false
        val items = read()
        check(items.size < 20) { "Open Scribefold to finish saving shared text first." }
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT).orEmpty()
        require(subject.length <= 512) { "Shared title is too large." }
        items.add(JSONObject().apply {
            put("id", UUID.randomUUID().toString())
            put("text", text)
            put("subject", subject)
            htmlFrom(intent)?.let { put("html", it) }
            put("receivedAt", System.currentTimeMillis())
        })
        write(items)
        return true
    }

    private fun payload(item: JSONObject): Map<String, Any?> = mapOf(
        "id" to item.getString("id"), "text" to item.getString("text"),
        "subject" to item.getString("subject"),
        "html" to item.optString("html").takeIf { it.isNotEmpty() }, "receivedAt" to item.getLong("receivedAt"),
        "owner" to item.optString("owner").takeIf { it.isNotEmpty() },
    )

    fun pending(): List<Map<String, Any?>> = read().map(::payload)

    fun claim(id: String, owner: String): Map<String, Any?> {
        require(owner.isNotBlank() && owner.length <= 128)
        val items = read()
        val item = items.firstOrNull { it.getString("id") == id }
            ?: throw IllegalArgumentException("Shared text is no longer pending.")
        if (!item.has("owner")) {
            item.put("owner", owner)
            write(items)
        }
        return payload(item)
    }

    fun acknowledge(id: String) {
        write(read().filterNot { it.getString("id") == id })
    }
}
