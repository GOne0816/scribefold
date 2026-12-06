package com.scribefold.notes

import android.app.Activity
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.os.Build
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config


@RunWith(RobolectricTestRunner::class)
@Config(sdk = [Build.VERSION_CODES.UPSIDE_DOWN_CAKE], manifest = Config.NONE)
class NoteRemindersTest {
    private val context = Robolectric.buildActivity(Activity::class.java).setup().get()
    private val alarms = shadowOf(context.getSystemService(AlarmManager::class.java)!!)
    private val notifications = shadowOf(context.getSystemService(NotificationManager::class.java)!!)
    private val reminders = NoteReminders(context)

    @Test fun deliveredAlarmShowsCalendarDetailsAndLeavesTheScheduleBeforeOpening() {
        val whenMs = System.currentTimeMillis() + 2_000
        reminders.save("account-a", "note-a", "calendar:exam", whenMs)
        reminders.describe("account-a", "note-a", false, mapOf(
            "calendar:exam" to mapOf("title" to "Final exam", "body" to "Exam schedule · School calendar"),
        ))
        val alarm = checkNotNull(alarms.nextScheduledAlarm)
        val broadcast = shadowOf(alarm.operation).savedIntent
        assertTrue(notifications.allNotifications.isEmpty())

        // The app reads wall time while Robolectric exposes the scheduled broadcast.
        Thread.sleep(maxOf(0, whenMs - System.currentTimeMillis() + 50))
        reminders.fire(broadcast)
        val notification = notifications.allNotifications.single()
        assertEquals("Final exam", notification.extras.getCharSequence(Notification.EXTRA_TITLE))
        assertEquals("Exam schedule · School calendar", notification.extras.getCharSequence(Notification.EXTRA_TEXT))
        assertEquals("Scribefold reminder", notification.publicVersion.extras.getCharSequence(Notification.EXTRA_TITLE))
        assertTrue(reminders.forNote("account-a", "note-a").isEmpty())
        assertTrue(reminders.scheduledNotes("account-a").isEmpty())
        assertEquals(
            mapOf("owner" to "account-a", "note" to "note-a"),
            reminders.opened(shadowOf(notification.contentIntent).savedIntent),
        )
        assertEquals(null, reminders.opened(shadowOf(notification.contentIntent).savedIntent))
        assertTrue(reminders.forNote("account-b", "note-a").isEmpty())
    }

    @Test fun protectingANoteRedactsAQueuedReminder() {
        val whenMs = System.currentTimeMillis() + 2_000
        reminders.save("account-a", "note-a", "", whenMs, "Private title", "Private details")
        reminders.describe("account-a", "note-a", true, emptyMap())
        val alarm = checkNotNull(alarms.nextScheduledAlarm)
        val broadcast = shadowOf(alarm.operation).savedIntent
        Thread.sleep(maxOf(0, whenMs - System.currentTimeMillis() + 50))
        reminders.fire(broadcast)
        val notification = notifications.allNotifications.single()
        assertEquals("Scribefold reminder", notification.extras.getCharSequence(Notification.EXTRA_TITLE))
        assertTrue(reminders.forNote("account-a", "note-a").isEmpty())
    }

    @Test fun deletingCalendarItemsKeepsNoteAndOtherAccountReminders() {
        val whenMs = System.currentTimeMillis() + 60_000
        reminders.save("account-a", "note-a", "", whenMs)
        reminders.save("account-a", "note-a", "calendar:exam", whenMs)
        reminders.save("account-b", "note-a", "calendar:exam", whenMs)
        assertEquals(3, alarms.scheduledAlarms.size)

        reminders.prune("account-a", "note-a", emptySet())
        assertEquals("", reminders.forNote("account-a", "note-a").single()["item"])
        assertEquals("calendar:exam", reminders.forNote("account-b", "note-a").single()["item"])
        assertEquals(2, alarms.scheduledAlarms.size)

        reminders.prune("account-a", "note-a", null)
        assertTrue(reminders.forNote("account-a", "note-a").isEmpty())
        assertFalse(reminders.forNote("account-b", "note-a").isEmpty())
        assertEquals(1, alarms.scheduledAlarms.size)
    }
}
