package com.salahpath.app.adhan_app

import android.content.Context
import com.gdelataillade.alarm.api.AlarmApiImpl
import com.gdelataillade.alarm.services.AlarmStorage

/**
 * Android forgets every scheduled alarm when an app is updated (and when the
 * phone's cleaner force-stops it), but the alarm plugin keeps its own record
 * of them. This re-arms every adhan that is still in the future from that
 * record, with no screen and no Flutter, whenever the app's process starts:
 * after an update, after a reboot, and whenever the keep-alive service starts.
 */
object AlarmRestorer {
    @Volatile private var running = false

    fun restore(context: Context) {
        if (Diag.safeMode(context)) return
        if (running) return
        running = true
        val app = context.applicationContext
        Thread {
            try {
                val now = System.currentTimeMillis()
                val api = AlarmApiImpl(app)
                for (alarm in AlarmStorage(app).getSavedAlarms()) {
                    // Only the future: a past one would ring the moment it is set.
                    // Ids under 1000 are the old scheme, which the app may be
                    // replacing right now: never bring back one it removed.
                    if (alarm.id < 999 &&
                        AlarmStorage(app).getSavedAlarms().none { it.id == alarm.id }
                    ) continue
                    if (alarm.dateTime.time > now + 5_000) {
                        try {
                            api.setAlarm(alarm)
                        } catch (e: Exception) {
                        }
                    }
                }
            } catch (e: Throwable) {
            } finally {
                BackupTrigger.arm(app)
                running = false
            }
        }.start()
    }
}
