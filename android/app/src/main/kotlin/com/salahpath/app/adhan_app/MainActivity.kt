package com.salahpath.app.adhan_app

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var channel: MethodChannel
    private var preview: MediaPlayer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "adhan/system")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                // Time since boot, including deep sleep. The user cannot change it.
                "elapsedRealtime" -> result.success(SystemClock.elapsedRealtime())
                "bootCount" -> result.success(
                    try {
                        Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT)
                    } catch (e: Exception) {
                        -1
                    }
                )
                "allowAlarmsInDnd" -> result.success(allowAlarmsInDnd())

                // The alarm stream volume: what the adhan will actually use.
                "alarmVolume" -> {
                    val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                    result.success(
                        mapOf(
                            "current" to am.getStreamVolume(AudioManager.STREAM_ALARM),
                            "max" to am.getStreamMaxVolume(AudioManager.STREAM_ALARM),
                        )
                    )
                }
                "openSoundSettings" -> result.success(openSettings(Settings.ACTION_SOUND_SETTINGS))

                // Android 14+: full-screen notifications (the screen turning on
                // over the lock screen) can be switched off per app.
                "fullScreenIntentGranted" -> result.success(fullScreenIntentGranted())
                "openFullScreenIntentSettings" -> result.success(openFullScreenIntentSettings())

                // Preview on the SAME audio stream the adhan alarm uses, so the
                // volume the user hears is the volume the adhan will have.
                "previewStart" -> startPreview(call.argument<String>("source"), result)
                "previewStop" -> {
                    stopPreview()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        stopPreview()
        super.onDestroy()
    }

    private fun startPreview(source: String?, result: MethodChannel.Result) {
        stopPreview()
        if (source.isNullOrEmpty()) {
            result.success(false)
            return
        }
        var answered = false
        fun answer(ok: Boolean) {
            if (!answered) {
                answered = true
                result.success(ok)
            }
        }
        try {
            val mp = MediaPlayer()
            preview = mp
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            mp.setDataSource(source) // a file path or an https URL
            mp.setOnPreparedListener {
                // The phone's volume keys now change the alarm volume.
                volumeControlStream = AudioManager.STREAM_ALARM
                it.start()
                answer(true)
            }
            mp.setOnCompletionListener {
                stopPreview()
                channel.invokeMethod("previewEnded", null)
            }
            mp.setOnErrorListener { _, _, _ ->
                val wasAnswered = answered
                stopPreview()
                answer(false)
                if (wasAnswered) channel.invokeMethod("previewEnded", null)
                true
            }
            mp.prepareAsync()
        } catch (e: Exception) {
            stopPreview()
            answer(false)
        }
    }

    private fun stopPreview() {
        try {
            preview?.release()
        } catch (e: Exception) {
            // already released
        }
        preview = null
        volumeControlStream = AudioManager.USE_DEFAULT_STREAM_TYPE
    }

    private fun openSettings(action: String): Boolean = try {
        startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    private fun fullScreenIntentGranted(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.canUseFullScreenIntent()
    }

    private fun openFullScreenIntentSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        return try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
                    .setData(Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            true
        } catch (e: Exception) {
            false
        }
    }

    /**
     * With Do-Not-Disturb access, adds "alarms" to the DND exceptions so the
     * adhan (played on the alarm stream) always gets through.
     */
    private fun allowAlarmsInDnd(): Boolean {
        // Before Android 9 alarms always pass priority-only DND.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return true
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.isNotificationPolicyAccessGranted) return false
        return try {
            val p = nm.notificationPolicy
            val alarms = NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS
            if ((p.priorityCategories and alarms) == 0) {
                val cats = p.priorityCategories or alarms
                val updated = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    NotificationManager.Policy(
                        cats,
                        p.priorityCallSenders,
                        p.priorityMessageSenders,
                        p.suppressedVisualEffects,
                        p.priorityConversationSenders,
                    )
                } else {
                    NotificationManager.Policy(
                        cats,
                        p.priorityCallSenders,
                        p.priorityMessageSenders,
                        p.suppressedVisualEffects,
                    )
                }
                nm.notificationPolicy = updated
            }
            true
        } catch (e: Exception) {
            false
        }
    }
}
