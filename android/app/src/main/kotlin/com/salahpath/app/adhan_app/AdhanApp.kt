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
        Diag.logExitReasons(this)
        Diag.log(this, "التطبيق اشتغل في الخلفية/الواجهة")
        AlarmRestorer.restore(this)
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
