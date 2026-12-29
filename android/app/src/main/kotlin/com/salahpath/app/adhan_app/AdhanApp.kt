package com.salahpath.app.adhan_app

import android.app.Application
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import com.gdelataillade.alarm.alarm.AlarmService

/**
 * Lives as long as the app's process does, with or without a screen. While an
 * adhan is playing, it stops it when:
 *  - any volume key is pressed (the system announces every volume change),
 *  - the phone is put on silent / mute,
 *  - a phone call starts or rings, so the adhan never talks over a call.
 * That works even when the adhan is only a notification and the app's screen
 * never opened.
 */
class AdhanApp : Application() {
    private val handler = Handler(Looper.getMainLooper())
    private var wasRinging = false
    private var lastStopReason = "خلص لوحده أو من الإشعار"

    override fun onCreate() {
        super.onCreate()
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            try {
                Diag.noteCrash(this, t.name, e)
            } catch (_: Throwable) {
            }
            previous?.uncaughtException(t, e)
        }
        Diag.log(this, "التطبيق اشتغل في الخلفية/الواجهة")
        // Heavy start-up work waits a few seconds so the first screen is not
        // competing with it for the phone's CPU.
        handler.postDelayed({ Diag.logExitReasons(this) }, 4000)
        // Late enough that an open app has finished arranging its alarms.
        handler.postDelayed({ AlarmRestorer.restore(this) }, 20_000)
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (AlarmService.ringingAlarmIds.isNotEmpty()) lastStopReason = "زرار صوت أو كتم"
                stopIfRinging()
            }
        }
        val filter = IntentFilter().apply {
            addAction("android.media.VOLUME_CHANGED_ACTION")
            addAction(AudioManager.RINGER_MODE_CHANGED_ACTION)
        }
        try {
            registerReceiver(receiver, filter)
        } catch (e: Exception) {
            // The call watcher below still works.
        }
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        handler.post(object : Runnable {
            override fun run() {
                try {
                    val now = AlarmService.ringingAlarmIds.isNotEmpty()
                    if (now && !wasRinging) {
                        lastStopReason = "خلص لوحده أو من الإشعار"
                        Diag.log(this@AdhanApp, "الأذان بدأ يرن (${AlarmService.ringingAlarmIds})")
                        if (AlarmService.ringingAlarmIds.any { it != 999 }) Usage.add(this@AdhanApp, "adhan_rang")
                        dropIfLate()
                    }
                    if (!now && wasRinging) Diag.log(this@AdhanApp, "الأذان وقف: $lastStopReason")
                    wasRinging = now
                    val mode = am.mode
                    if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_RINGTONE ||
                        mode == AudioManager.MODE_IN_COMMUNICATION
                    ) {
                        if (AlarmService.ringingAlarmIds.isNotEmpty()) lastStopReason = "مكالمة"
                        stopIfRinging()
                    }
                } catch (e: Exception) {
                }
                handler.postDelayed(this, 1000)
            }
        })
    }

    /**
     * An adhan delivered long after its time (the phone held it back until the
     * app was opened) is worse than none: it would sound in a stairwell at
     * 7:20. Silence it and leave a note instead.
     */
    private fun dropIfLate() {
        val ids = AlarmService.ringingAlarmIds.toList()
        Thread {
            try {
                val saved = com.gdelataillade.alarm.services.AlarmStorage(this).getSavedAlarms()
                val now = System.currentTimeMillis()
                for (id in ids) {
                    val a = saved.firstOrNull { it.id == id } ?: continue
                    val lateMin = (now - a.dateTime.time) / 60_000
                    val lateMs = now - a.dateTime.time
                    if (id != 999 && lateMs in 0..6 * 3_600_000L) Diag.addLate(this, lateMs / 1000)
                    if (lateMs > 10 * 60_000) {
                        lastStopReason = "متأخر $lateMin دقيقة، اتلغى"
                        handler.post { stopIfRinging() }
                    }
                }
            } catch (e: Exception) {
            }
        }.start()
    }

    private fun notifyMissed(title: String, at: Long) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                nm.createNotificationChannel(
                    android.app.NotificationChannel("adhan_missed", "أذان فات", android.app.NotificationManager.IMPORTANCE_DEFAULT)
                )
            }
            val icon = resources.getIdentifier("ic_stat_adhan", "drawable", packageName)
            val time = java.text.SimpleDateFormat("HH:mm", java.util.Locale.US).format(java.util.Date(at))
            val n = android.app.Notification.Builder(this, "adhan_missed")
                .setSmallIcon(if (icon != 0) icon else applicationInfo.icon)
                .setContentTitle("فات: " + title.replace(" دلوقتي", ""))
                .setContentText("كان الساعة $time. الموبايل اتأخر في تشغيله فاتلغى.")
                .setAutoCancel(true)
                .build()
            nm.notify(7100 + (at / 60_000 % 1000).toInt(), n)
        } catch (e: Exception) {
        }
    }

    private fun stopIfRinging() {
        try {
            val ids = AlarmService.ringingAlarmIds
            if (ids.isEmpty()) return
            val service = AlarmService.instance ?: return
            for (id in ids) service.handleStopAlarmCommand(id)
        } catch (e: Exception) {
        }
    }
}
