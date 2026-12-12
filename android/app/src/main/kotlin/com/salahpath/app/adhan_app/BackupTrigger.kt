package com.salahpath.app.adhan_app

import android.app.AlarmManager
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.gdelataillade.alarm.alarm.AlarmService
import com.gdelataillade.alarm.api.AlarmApiImpl
import com.gdelataillade.alarm.services.AlarmStorage
import java.util.Date

/**
 * A second, independent trigger for the next few adhans.
 *
 * Some phones (Infinix/Transsion among them) never deliver a background app's
 * normal alarms, so the adhan only rings when the app is opened by hand. This
 * one is armed from inside the always-running foreground service with an
 * in-process listener, which the phone's alarm blocker does not intercept.
 * It fires three seconds after the normal alarm and does nothing if that one
 * already rang.
 */
object BackupTrigger {
    private val handler = Handler(Looper.getMainLooper())
    private val armed = ArrayList<AlarmManager.OnAlarmListener>()
    private const val GRACE_MS = 3_000L

    @Synchronized
    fun arm(context: Context) {
        val app = context.applicationContext
        if (Diag.safeMode(app)) return
        val am = app.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        try {
            for (l in armed) am.cancel(l)
            armed.clear()
            val now = System.currentTimeMillis()
            val next = AlarmStorage(app).getSavedAlarms()
                .filter { it.dateTime.time + GRACE_MS > now + 1_000 }
                .sortedBy { it.dateTime.time }
                .take(4)
            for (alarm in next) {
                val at = alarm.dateTime.time + GRACE_MS
                val listener = AlarmManager.OnAlarmListener { fire(app, alarm.id, alarm.dateTime.time) }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    am.setExactAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP, at, "adhan-backup",
                        java.util.concurrent.Executor { handler.post(it) }, listener
                    )
                } else {
                    am.setExact(AlarmManager.RTC_WAKEUP, at, "adhan-backup", listener, handler)
                }
                armed.add(listener)
            }
        } catch (e: Throwable) {
            Diag.log(app, "الاحتياطي معرفش يتظبط: ${e.javaClass.simpleName}")
        }
    }

    private fun fire(app: Context, id: Int, plannedAt: Long) {
        Thread {
            try {
                val ringing = AlarmService.ringingAlarmIds.isNotEmpty()
                val alarm = AlarmStorage(app).getSavedAlarms()
                    .firstOrNull { it.id == id && it.dateTime.time == plannedAt }
                if (ringing || alarm == null) {
                    Diag.log(app, "الاحتياطي: الأذان الأساسي اشتغل، مفيش حاجة أعملها ($id)")
                } else {
                    Diag.log(app, "الاحتياطي: الأذان الأساسي ماجاش، بشغّله دلوقتي ($id)")
                    AlarmApiImpl(app).setAlarm(alarm.copy(dateTime = Date(System.currentTimeMillis() + 2_000)))
                }
            } catch (e: Throwable) {
                Diag.log(app, "الاحتياطي فشل: ${e.javaClass.simpleName}")
            }
            arm(app)
        }.start()
    }
}
