package com.salahpath.app.adhan_app

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.AlarmManager
import android.content.Context
import android.os.Build
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** A small on-phone log, so a missed adhan can be explained instead of guessed. */
object Diag {
    private const val PREFS = "adhan_diag"
    private const val KEY = "log"
    private const val EXIT_SEEN = "exit_seen"
    private val fmt = SimpleDateFormat("d/M HH:mm:ss", Locale.US)

    @Synchronized
    fun log(c: Context, msg: String) {
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val lines = (p.getString(KEY, "") ?: "").split("\n").filter { it.isNotBlank() }.toMutableList()
        lines.add("${fmt.format(Date())}  $msg")
        while (lines.size > 80) lines.removeAt(0)
        p.edit().putString(KEY, lines.joinToString("\n")).apply()
    }

    /** Why Android ended this app's earlier processes (API 30+). */
    fun logExitReasons(c: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        try {
            val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val seen = p.getLong(EXIT_SEEN, 0L)
            val am = c.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            var newest = seen
            for (e in am.getHistoricalProcessExitReasons(c.packageName, 0, 6).reversed()) {
                if (e.timestamp <= seen) continue
                newest = maxOf(newest, e.timestamp)
                log(c, "التطبيق اتقفل (${fmt.format(Date(e.timestamp))}): ${reasonName(e.reason)}")
            }
            p.edit().putLong(EXIT_SEEN, newest).apply()
        } catch (e: Exception) {
        }
    }

    private fun reasonName(r: Int): String = when (r) {
        ApplicationExitInfo.REASON_USER_REQUESTED -> "المستخدم أو مسح الكل"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "الذاكرة خلصت"
        ApplicationExitInfo.REASON_OTHER -> "النظام (تنظيف أو قفل)"
        ApplicationExitInfo.REASON_SIGNALED -> "النظام قتله"
        ApplicationExitInfo.REASON_CRASH, ApplicationExitInfo.REASON_CRASH_NATIVE -> "كراش"
        ApplicationExitInfo.REASON_FREEZER -> "تجميد الخلفية"
        ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "تغيير إذن"
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "استهلاك زيادة"
        ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "اعتماد وقع"
        ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "فشل بدء"
        else -> "سبب $r"
    }

    fun report(c: Context): String {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val head = StringBuilder()
        head.append("الإصدار: ").append(Build.MANUFACTURER).append(' ').append(Build.MODEL)
            .append(" · أندرويد ").append(Build.VERSION.RELEASE).append('\n')
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            head.append("منبهات دقيقة مسموحة: ").append(if (am.canScheduleExactAlarms()) "أيوه" else "لأ!").append('\n')
        }
        val next = am.nextAlarmClock
        head.append("أقرب منبه في النظام: ")
            .append(if (next == null) "مفيش" else fmt.format(Date(next.triggerTime))).append('\n')
        try {
            val pm = c.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
            head.append("البطارية بدون قيود: ")
                .append(if (pm.isIgnoringBatteryOptimizations(c.packageName)) "أيوه" else "لأ").append('\n')
            val um = c.getSystemService(Context.USAGE_STATS_SERVICE) as android.app.usage.UsageStatsManager
            head.append("فئة التطبيق عند النظام: ").append(um.appStandbyBucket).append(" (10 نشط، 20 شغال، 30 عادي، 40 نادر، 45 مقيّد)\n")
            val act = c.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            head.append("الخلفية مقيّدة: ").append(if (act.isBackgroundRestricted) "أيوه!" else "لأ").append('\n')
        } catch (e: Exception) {
        }
        head.append("---\n")
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return head.toString() + (p.getString(KEY, "") ?: "")
    }

    fun clear(c: Context) {
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(KEY).apply()
    }
}
