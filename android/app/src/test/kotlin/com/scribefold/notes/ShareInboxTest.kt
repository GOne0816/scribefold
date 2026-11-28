package com.scribefold.notes

import android.content.Intent
import android.content.SharedPreferences
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.IOException

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class ShareInboxTest {
    private lateinit var preferences: SharedPreferences
    private lateinit var inbox: ShareInbox
    private fun share(text: String) = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_TEXT, text)
        putExtra(Intent.EXTRA_SUBJECT, "Shared article")
    }

    @Before fun setup() {
        preferences = RuntimeEnvironment.getApplication().getSharedPreferences("test-shares", 0)
        preferences.edit().clear().commit()
        inbox = ShareInbox(preferences)
    }

    @Test fun pendingSurvivesRecreationAndClaimCannotChangeAccounts() {
        assertTrue(inbox.enqueue(share("https://example.com/read")))
        val reopened = ShareInbox(preferences)
        val id = reopened.pending().single()["id"] as String
        assertEquals("Shared article", reopened.pending().single()["subject"])
        assertEquals("guest", reopened.claim(id, "guest")["owner"])
        assertEquals("guest", ShareInbox(preferences).claim(id, "google-user")["owner"])
        reopened.acknowledge(id)
        reopened.acknowledge(id)
        assertTrue(ShareInbox(preferences).pending().isEmpty())
    }

    @Test fun separateIntentDeliveriesKeepIdenticalTextAsSeparateNotes() {
        val intent = share("Same content intentionally shared twice")
        inbox.enqueue(intent)
        inbox.enqueue(intent)
        val ids = inbox.pending().map { it["id"] }.toSet()
        assertEquals(2, ids.size)
        inbox.acknowledge(ids.first() as String)
        assertEquals(1, inbox.pending().size)
    }

    @Test fun supportsPlainTextAndHtmlFallbackButRejectsFilesAndEmptyInput() {
        assertEquals("Line one\nLine two", ShareInbox.textFrom(share("Line one\r\nLine two")))
        val html = Intent(Intent.ACTION_SEND).apply {
            type = "text/html"
            putExtra(Intent.EXTRA_HTML_TEXT, "<p>Hello <b>world</b></p>")
        }
        assertEquals("Hello world", ShareInbox.textFrom(html)?.trim())
        assertFalse(inbox.enqueue(share("   \n")))
        assertFalse(inbox.enqueue(share("image").setType("image/png")))
        assertFalse(inbox.enqueue(Intent(Intent.ACTION_VIEW).setType("text/plain")))
        assertFalse(inbox.enqueue(share("Old share from Recents").addFlags(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY)))
        assertTrue(inbox.pending().isEmpty())
    }

    @Test fun excessiveSharesAreRejectedWithoutDiscardingExistingContent() {
        assertThrows(IllegalArgumentException::class.java) { inbox.enqueue(share("a".repeat(120001))) }
        assertThrows(IllegalArgumentException::class.java) { inbox.enqueue(share("line\n".repeat(1000))) }
        assertThrows(IllegalArgumentException::class.java) {
            inbox.enqueue(share("Valid body").putExtra(Intent.EXTRA_SUBJECT, "x".repeat(513)))
        }
        repeat(20) { inbox.enqueue(share("Thought $it")) }
        assertThrows(IllegalStateException::class.java) { inbox.enqueue(share("overflow")) }
        assertEquals(20, inbox.pending().size)
    }

    @Test fun failedCommitDoesNotPretendAnIncomingShareWasSaved() {
        val failed = object : SharedPreferences by preferences {
            override fun edit(): SharedPreferences.Editor {
                val editor = preferences.edit()
                return object : SharedPreferences.Editor by editor {
                    override fun putString(key: String?, value: String?): SharedPreferences.Editor {
                        editor.putString(key, value)
                        return this
                    }
                    override fun commit() = false
                }
            }
        }
        assertThrows(IOException::class.java) { ShareInbox(failed).enqueue(share("Keep in source app")) }
        assertTrue(inbox.pending().isEmpty())
    }
}
