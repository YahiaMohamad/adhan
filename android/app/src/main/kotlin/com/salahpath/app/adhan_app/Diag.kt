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

    private const val CRASHES = "crashes"

    /** Records a crash (with its stack) and when it happened. */
    fun noteCrash(c: Context, thread: String, e: Throwable) {
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val recent = (p.getString(CRASHES, "") ?: "").split(",").mapNotNull { it.toLongOrNull() }
            .filter { now - it < 10 * 60_000 } + now
        val top = e.stackTrace.take(6).joinToString(" | ") { "${it.className.substringAfterLast('.')}.${it.methodName}:${it.lineNumber}" }
        val lines = (p.getString(KEY, "") ?: "").split("\n").filter { it.isNotBlank() }.toMutableList()
        lines.add("${fmt.format(Date(now))}  كراش ($thread): ${e.javaClass.simpleName}: ${e.message} @ $top")
        while (lines.size > 80) lines.removeAt(0)
        p.edit().putString(KEY, lines.joinToString("\n")).putString(CRASHES, recent.joinToString(",")).commit()
    }

    /** After two crashes in ten minutes the extras stay off so the app can open. */
    fun safeMode(c: Context): Boolean {
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        return (p.getString(CRASHES, "") ?: "").split(",").mapNotNull { it.toLongOrNull() }
            .count { now - it < 10 * 60_000 } >= 2
    }

    private const val LATE = "late"

    /** One adhan's real delay, in seconds, kept for the last 20. */
    @Synchronized
    fun addLate(c: Context, seconds: Long) {
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val list = (p.getString(LATE, "") ?: "").split(",").mapNotNull { it.toLongOrNull() }.toMutableList()
        list.add(seconds)
        while (list.size > 20) list.removeAt(0)
        p.edit().putString(LATE, list.joinToString(",")).apply()
    }

    private fun punctuality(c: Context): String {
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val l = (p.getString(LATE, "") ?: "").split(",").mapNotNull { it.toLongOrNull() }
        if (l.isEmpty()) return "الدقة: لسه مفيش أذان اتسجّل.\n"
        val onTime = l.count { it <= 90 }
        val sorted = l.sorted()
        val median = sorted[sorted.size / 2] / 60
        val worst = sorted.last() / 60
        val verdict = when {
            onTime == l.size -> "كل الأذانات في وقتها."
            onTime * 10 >= l.size * 8 -> "الغالب في وقته."
            else -> "الموبايل بيأخّر منبهات التطبيق (الوسيط $median دقيقة، الأسوأ $worst دقيقة). ده من نظام الشركة مش من المواعيد."
        }
        return "الدقة: $onTime من ${l.size} في وقتها (±دقيقة ونص). $verdict\n"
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
        head.append("قارئ الإشعارات: ").append(if (AdhanListenerService.isEnabled(c)) "مفعّل" else "مش مفعّل").append('\n')
        try {
            val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            head.append("الإشعارات مسموحة: ").append(if (nm.areNotificationsEnabled()) "أيوه" else "لأ!").append('\n')
            if (Build.VERSION.SDK_INT >= 34) {
                head.append("شاشة كاملة وقت الأذان: ").append(if (nm.canUseFullScreenIntent()) "أيوه" else "لأ!").append('\n')
            }
            val audio = c.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
            head.append("صوت المنبه: ").append(audio.getStreamVolume(android.media.AudioManager.STREAM_ALARM))
                .append(" من ").append(audio.getStreamMaxVolume(android.media.AudioManager.STREAM_ALARM)).append('\n')
        } catch (e: Exception) {
        }
        head.append(punctuality(c))
        val dropped = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("dropped", null)
        if (dropped != null) head.append("آخر أذان اتلغى لأنه اتأخر: ").append(dropped).append(" دقيقة\n")
        head.append("---\n")
        val p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return head.toString() + (p.getString(KEY, "") ?: "")
    }

    fun clear(c: Context) {
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(KEY).apply()
    }
}
