package com.scribefold.notes

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import org.json.JSONObject
import java.security.MessageDigest

/** Schedules and their notification labels are local to this device. */
internal class NoteReminders(private val context: Context) {
    private val preferences = context.getSharedPreferences("note_reminders", Context.MODE_PRIVATE)
    private val alarms = checkNotNull(context.getSystemService(AlarmManager::class.java))
    private val notifications = checkNotNull(context.getSystemService(NotificationManager::class.java))

    data class Record(
        val owner: String, val note: String, val item: String, val whenMs: Long,
        val delivered: Boolean = false, val title: String = "", val body: String = "",
    ) {
        fun json() = JSONObject()
            .put("owner", owner).put("note", note).put("item", item)
            .put("whenMs", whenMs).put("delivered", delivered)
            .put("title", title).put("body", body)
        fun toMap() = mapOf("note" to note, "item" to item, "whenMs" to whenMs)
    }

    companion object {
        private const val CHANNEL = "note_reminders"
        private const val NOTIFICATION = 1
        private const val FIRE = "com.scribefold.notes.reminder.FIRE"
        private const val DISMISS = "com.scribefold.notes.reminder.DISMISS"
        private const val DEFAULT_TITLE = "Scribefold reminder"
        private const val DEFAULT_BODY = "Tap to open the note."
        const val OPEN = "com.scribefold.notes.reminder.OPEN"
    }

    private fun id(owner: String, note: String, item: String): String {
        require(owner.length in 1..200 && note.length in 1..128 && item.length <= 260)
        val scope = org.json.JSONArray().put(owner).put(note).put(item).toString()
        return MessageDigest.getInstance("SHA-256").digest(scope.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
    }

    private fun decode(raw: String?): Record? {
        if (raw == null) return null
        return try {
            val data = JSONObject(raw)
            Record(data.getString("owner"), data.getString("note"), data.getString("item"),
                data.getLong("whenMs"), data.optBoolean("delivered"),
                data.optString("title"), data.optString("body"))
        } catch (_: Exception) { null }
    }

    private fun stored() = preferences.all.mapNotNull { (key, value) ->
        decode(value as? String)?.let { key to it }
    }

    fun enabled(): Boolean {
        val channelEnabled = Build.VERSION.SDK_INT < 26 ||
            notifications.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        return notifications.areNotificationsEnabled() && channelEnabled
    }

    fun forNote(owner: String, note: String) = stored().asSequence()
        .map { it.second }.filter { !it.delivered && it.owner == owner && it.note == note }
        .sortedBy { it.whenMs }.map { it.toMap() }.toList()

    fun scheduledNotes(owner: String) = stored().asSequence()
        .map { it.second }.filter { !it.delivered && it.owner == owner }
        .map { it.note }.distinct().toList()

    fun observe(listener: SharedPreferences.OnSharedPreferenceChangeListener) =
        preferences.registerOnSharedPreferenceChangeListener(listener)

    fun stopObserving(listener: SharedPreferences.OnSharedPreferenceChangeListener) =
        preferences.unregisterOnSharedPreferenceChangeListener(listener)

    private fun label(value: String?, limit: Int) =
        value.orEmpty().trim().replace(Regex("\\s+"), " ").take(limit)

    fun describe(owner: String, note: String, redact: Boolean, text: Map<String, Map<String, String>>) {
        val edit = preferences.edit()
        var changed = false
        for ((key, record) in stored()) {
            if (record.owner != owner || record.note != note) continue
            if (redact && record.delivered) {
                notifications.cancel(key, NOTIFICATION)
                edit.remove(key)
                changed = true
            } else if (!record.delivered) {
                val updated = record.copy(
                    title = if (redact) "" else label(text[record.item]?.get("title"), 120),
                    body = if (redact) "" else label(text[record.item]?.get("body"), 240),
                )
                if (updated != record) {
                    edit.putString(key, updated.json().toString())
                    changed = true
                }
            }
        }
        if (changed) check(edit.commit())
    }

    private fun alarm(key: String, whenMs: Long, flags: Int): PendingIntent? =
        PendingIntent.getBroadcast(
            context, 0,
            Intent(context, NoteReminderReceiver::class.java).setAction(FIRE)
                .setData(Uri.parse("scribefold-reminder://alarm/$key"))
                .putExtra("whenMs", whenMs),
            flags or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun schedule(key: String, whenMs: Long) {
        val intent = checkNotNull(alarm(key, whenMs, PendingIntent.FLAG_UPDATE_CURRENT))
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, maxOf(whenMs, System.currentTimeMillis()), intent)
    }

    fun save(owner: String, note: String, item: String, whenMs: Long, title: String? = null, body: String? = null) {
        require(whenMs > System.currentTimeMillis() && enabled())
        val key = id(owner, note, item)
        val previous = preferences.getString(key, null)
        val record = Record(owner, note, item, whenMs, title = label(title, 120), body = label(body, 240))
        check(preferences.edit().putString(key, record.json().toString()).commit())
        try {
            schedule(key, whenMs)
        } catch (error: Exception) {
            if (previous == null) preferences.edit().remove(key).commit()
            else {
                preferences.edit().putString(key, previous).commit()
                decode(previous)?.takeUnless { it.delivered }?.let { schedule(key, it.whenMs) }
            }
            throw error
        }
        notifications.cancel(key, NOTIFICATION)
    }

    private fun remove(key: String) {
        check(preferences.edit().remove(key).commit())
        alarm(key, 0, PendingIntent.FLAG_NO_CREATE)?.let { alarms.cancel(it); it.cancel() }
        notifications.cancel(key, NOTIFICATION)
    }

    fun cancel(owner: String, note: String, item: String) = remove(id(owner, note, item))

    fun prune(owner: String, note: String, keep: Set<String>?) {
        for ((key, record) in stored()) {
            if (record.owner == owner && record.note == note &&
                (keep == null || record.item.isNotEmpty() && record.item !in keep)) remove(key)
        }
    }

    fun resumeAfterBoot() {
        for ((key, record) in stored()) {
            if (!record.delivered) schedule(key, record.whenMs)
        }
    }

    fun fire(intent: Intent) {
        val key = intent.data?.lastPathSegment ?: return
        val record = decode(preferences.getString(key, null)) ?: return
        if (intent.getLongExtra("whenMs", -1) != record.whenMs) return
        if (intent.action == DISMISS && record.delivered) {
            preferences.edit().remove(key).apply()
            return
        }
        if (intent.action != FIRE || record.delivered) return
        if (record.whenMs > System.currentTimeMillis()) {
            schedule(key, record.whenMs)
            return
        }
        if (Build.VERSION.SDK_INT >= 26) {
            notifications.createNotificationChannel(NotificationChannel(CHANNEL, "Note reminders", NotificationManager.IMPORTANCE_DEFAULT))
        }
        if (!enabled()) return
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).setAction(OPEN)
                .setData(Uri.parse("scribefold-reminder://open/$key"))
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val dismiss = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, NoteReminderReceiver::class.java).setAction(DISMISS)
                .setData(Uri.parse("scribefold-reminder://dismiss/$key"))
                .putExtra("whenMs", record.whenMs),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val publicVersion = builder().setContentTitle(DEFAULT_TITLE).setContentText(DEFAULT_BODY).build()
        val body = record.body.ifEmpty { DEFAULT_BODY }
        notifications.notify(key, NOTIFICATION, builder()
            .setContentTitle(record.title.ifEmpty { DEFAULT_TITLE })
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .setContentIntent(open)
            .setDeleteIntent(dismiss)
            .setAutoCancel(true)
            .build())
        preferences.edit().putString(key, record.copy(delivered = true, title = "", body = "").json().toString()).commit()
    }

    @Suppress("DEPRECATION")
    private fun builder() = (if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
        else Notification.Builder(context)).setSmallIcon(R.drawable.ic_note_reminder)

    fun opened(intent: Intent): Map<String, String>? {
        if (intent.action != OPEN) return null
        val key = intent.data?.lastPathSegment ?: return null
        if (!key.matches(Regex("[a-f0-9]{64}"))) return null
        val record = decode(preferences.getString(key, null)) ?: return null
        if (!record.delivered) return null
        preferences.edit().remove(key).apply()
        return mapOf("owner" to record.owner, "note" to record.note)
    }
}


class NoteReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminders = NoteReminders(context)
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            reminders.resumeAfterBoot()
        } else {
            reminders.fire(intent)
        }
    }
}
