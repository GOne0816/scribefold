package com.scribefold.notes

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.content.SharedPreferences
import android.Manifest
import android.os.Build
import android.content.pm.PackageManager
import androidx.activity.result.contract.ActivityResultContracts
import android.os.Bundle
import android.widget.Toast

open class MainActivity : FlutterFragmentActivity() {
    private val inbox by lazy { ShareInbox(getSharedPreferences("share_inbox", MODE_PRIVATE)) }
    private var shareChannel: MethodChannel? = null
    private var clipboardChannel: MethodChannel? = null
    private var imageChannel: MethodChannel? = null
    private var supportChannel: MethodChannel? = null
    private var reminderChannel: MethodChannel? = null
    private val reminders by lazy { NoteReminders(applicationContext) }
    private var openedReminder: Map<String, String>? = null
    private var permissionReply: MethodChannel.Result? = null
    private val schedulesChanged = SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
        reminderChannel?.invokeMethod("schedulesChanged", null)
    }
    private val reminderPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) {
        permissionReply?.success(reminders.enabled())
        permissionReply = null
    }
    private val images by lazy { NoteImages(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Recreation/Recents reopens the existing receipt, not a second note.
        if (savedInstanceState == null &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) receive(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receive(intent)
    }

    private fun receive(intent: Intent) {
        if (intent.action == NoteReminders.OPEN) {
            reminders.opened(intent)?.let {
                openedReminder = it
                reminderChannel?.invokeMethod("changed", null)
            }
            return
        }
        try {
            if (inbox.enqueue(intent)) shareChannel?.invokeMethod("changed", null)
        } catch (error: Exception) {
            val message = when (error) {
                is IllegalArgumentException -> "Share a shorter selection of text."
                is IllegalStateException -> "Open Scribefold to finish saving shared text first."
                else -> "Shared text could not be saved. Please share it again."
            }
            Toast.makeText(this, message, Toast.LENGTH_LONG).show()
        }
    }

    private val vault by lazy { NoteVault(this) }
    private var vaultChannel: MethodChannel? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        supportChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.scribefold.notes/support").also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method != "appInfo") result.notImplemented()
                else try { result.success(AppSupportInfo.read(this)) }
                catch (_: Exception) { result.error("app_info", "App version unavailable.", null) }
            }
        }
        vaultChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.scribefold.notes/vault").also { channel ->
            channel.setMethodCallHandler { call, result -> vault.handle(call, result) }
        }
        imageChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.scribefold.notes/images").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickImage" -> images.pick(result, call.argument<String>("source") ?: "gallery")
                    "saveImage" -> try {
                        images.save(requireNotNull(call.argument<String>("source")),
                            requireNotNull(call.argument<String>("name")), result)
                    } catch (_: Exception) { result.error("save", "Could not save image.", null) }
                    "exportArchive" -> try {
                        images.exportArchive(requireNotNull(call.argument<String>("markdown")),
                            requireNotNull(call.argument<String>("output")),
                            requireNotNull(call.argument<Map<String, String>>("images")), result)
                    } catch (_: Exception) { result.error("export", "Could not export images.", null) }
                    else -> result.notImplemented()
                }
            }
        }
        clipboardChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.scribefold.notes/clipboard").also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method != "copySensitive") {
                    result.notImplemented()
                } else {
                    try {
                        NoteClipboard.copySensitive(this, requireNotNull(call.argument<String>("text")))
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("clipboard", "Could not copy. Try again.", null)
                    }
                }
            }
        }
        reminderChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.scribefold.notes/reminders").also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    val owner = call.argument<String>("owner")
                    val note = call.argument<String>("note")
                    val item = call.argument<String>("item")
                    when (call.method) {
                        "permission" -> {
                            if (Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
                                permissionReply == null) {
                                permissionReply = result
                                reminderPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
                            } else result.success(reminders.enabled())
                        }
                        "list" -> result.success(reminders.forNote(requireNotNull(owner), requireNotNull(note)))
                        "save" -> {
                            reminders.save(requireNotNull(owner), requireNotNull(note), requireNotNull(item),
                                requireNotNull(call.argument<Number>("whenMs")).toLong(),
                                call.argument<String>("title"), call.argument<String>("body"))
                            result.success(null)
                        }
                        "scheduledNotes" -> result.success(reminders.scheduledNotes(requireNotNull(owner)))
                        "describe" -> {
                            reminders.describe(requireNotNull(owner), requireNotNull(note),
                                call.argument<Boolean>("redact") == true,
                                call.argument<Map<String, Map<String, String>>>("text").orEmpty())
                            result.success(null)
                        }
                        "cancel" -> {
                            reminders.cancel(requireNotNull(owner), requireNotNull(note), requireNotNull(item))
                            result.success(null)
                        }
                        "prune" -> {
                            reminders.prune(requireNotNull(owner), requireNotNull(note), call.argument<List<String>>("keep")?.toSet())
                            result.success(null)
                        }
                        "takeOpened" -> {
                            result.success(openedReminder)
                            openedReminder = null
                            if (intent.action == NoteReminders.OPEN) intent.action = null
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    if (permissionReply === result) permissionReply = null
                    result.error("reminder", "Could not update Android reminders.", null)
                }
            }
        }
        reminders.observe(schedulesChanged)
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.scribefold.notes/share_inbox").also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "pending" -> result.success(inbox.pending())
                        "claim" -> result.success(inbox.claim(
                            requireNotNull(call.argument<String>("id")),
                            requireNotNull(call.argument<String>("owner"))))
                        "acknowledge" -> {
                            inbox.acknowledge(requireNotNull(call.argument<String>("id")))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("share_inbox", "Incoming share could not be saved. Retry.", null)
                }
            }
        }
    }

    @Deprecated("System document picker callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == NoteImages.REQUEST) images.receive(resultCode, data)
        else if (requestCode == NoteImages.SAVE_REQUEST) images.receiveSave(resultCode, data)
        else super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        supportChannel?.setMethodCallHandler(null)
        supportChannel = null
        vaultChannel?.setMethodCallHandler(null)
        vault.close()
        images.close()
        imageChannel?.setMethodCallHandler(null)
        imageChannel = null
        shareChannel?.setMethodCallHandler(null)
        shareChannel = null
        reminders.stopObserving(schedulesChanged)
        reminderChannel?.setMethodCallHandler(null)
        reminderChannel = null
        permissionReply = null
        clipboardChannel?.setMethodCallHandler(null)
        clipboardChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
