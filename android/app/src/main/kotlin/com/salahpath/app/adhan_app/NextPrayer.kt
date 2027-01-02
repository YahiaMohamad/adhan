package com.salahpath.app.adhan_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import android.widget.RemoteViews
import org.json.JSONArray
import java.util.Calendar

/**
 * The next prayer, for the always-visible notification and the home-screen
 * widget. The app pushes the coming days' prayer times (computed in Dart);
 * both surfaces count down with Android's own chronometer, so they cost no
 * battery between updates.
 */
object NextPrayer {
    private const val PREFS = "adhan_native"
    private const val SCHEDULE = "schedule"
    private const val NEXT_ON = "next_notif_on"
    const val CHANNEL = "adhan_next"
    private val GOLD = 0xFFE7B84F.toInt()

    /** [at] is on the phone's clock (for countdowns), [show] is the time to print. */
    class Entry(val name: String, val at: Long, val show: Long)

    fun save(c: Context, json: String) {
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(SCHEDULE, json).apply()
    }

    fun notifOn(c: Context) =
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(NEXT_ON, false)

    fun setNotifOn(c: Context, on: Boolean) {
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(NEXT_ON, on).apply()
    }

    fun entries(c: Context): List<Entry> {
        return try {
            val a = JSONArray(c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(SCHEDULE, "[]"))
            (0 until a.length()).map {
                val o = a.getJSONObject(it)
                Entry(o.getString("n"), o.getLong("t"), o.optLong("s", o.getLong("t")))
            }
                .sortedBy { it.at }
        } catch (e: Exception) {
            emptyList()
        }
    }

    /** The first prayer after now, or null when the stored list ran out. */
    fun next(c: Context): Entry? {
        val now = System.currentTimeMillis()
        return entries(c).firstOrNull { it.at > now }
    }

    private fun digits(s: String) = s.map { if (it in '0'..'9') ('\u0660' + (it - '0')) else it }.joinToString("")

    fun clock12(at: Long): String {
        val cal = Calendar.getInstance().apply { timeInMillis = at }
        val h24 = cal.get(Calendar.HOUR_OF_DAY)
        val h = if (h24 % 12 == 0) 12 else h24 % 12
        val m = cal.get(Calendar.MINUTE).toString().padStart(2, '0')
        return digits("$h:$m") + (if (h24 < 12) " ص" else " م")
    }

    private val HIJRI_MONTHS = arrayOf(
        "محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
        "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة"
    )

    /** Today in the Umm al-Qura calendar, or "" below Android 7. */
    fun hijriToday(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return ""
        val cal = android.icu.util.IslamicCalendar()
        cal.calculationType = android.icu.util.IslamicCalendar.CalculationType.ISLAMIC_UMALQURA
        cal.timeInMillis = System.currentTimeMillis()
        val day = cal.get(android.icu.util.Calendar.DAY_OF_MONTH)
        val month = HIJRI_MONTHS[cal.get(android.icu.util.Calendar.MONTH)]
        val year = cal.get(android.icu.util.Calendar.YEAR)
        return digits("$day") + " " + month + " " + digits("$year")
    }

    private fun withDate(label: String): String {
        val date = hijriToday()
        return if (date.isEmpty()) label else "$label · $date"
    }

    /** Sunrise is not a prayer, so it is not called one. */
    private fun nextLabel(e: Entry?) = if (e?.name == "الشروق") "الجاي" else "الصلاة الجاية"

    /** When what is shown next goes stale: the prayer passes, or the day ends. */
    fun staleAt(prayerAt: Long): Long {
        val midnight = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_MONTH, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 1)
        }.timeInMillis
        return minOf(prayerAt + 3_000, midnight)
    }

    private fun openApp(c: Context, code: Int): PendingIntent {
        val launch = c.packageManager.getLaunchIntentForPackage(c.packageName)
            ?: Intent(c, MainActivity::class.java)
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(
            c, code, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    /** The visible "next prayer" notification, or null when it is switched off. */
    fun buildNotification(c: Context): Notification? {
        if (!notifOn(c)) return null
        val n = next(c) ?: return null
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "الصلاة الجاية", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val icon = c.resources.getIdentifier("ic_stat_adhan", "drawable", c.packageName)
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(c, CHANNEL)
        else @Suppress("DEPRECATION") Notification.Builder(c)
        b.setSmallIcon(if (icon != 0) icon else c.applicationInfo.icon)
            .setContentTitle("${n.name} ${clock12(n.show)}")
            .setContentText(withDate(nextLabel(n)))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(true)
            .setWhen(n.at)
            .setContentIntent(openApp(c, 11))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            b.setUsesChronometer(true)
            b.setChronometerCountDown(true)
        }
        return b.build()
    }

    fun widgetIds(c: Context): IntArray =
        AppWidgetManager.getInstance(c).getAppWidgetIds(ComponentName(c, NextPrayerWidget::class.java))

    fun updateWidgets(c: Context) {
        try {
            val ids = widgetIds(c)
            if (ids.isEmpty()) return
            val mgr = AppWidgetManager.getInstance(c)
            val rv = RemoteViews(c.packageName, R.layout.widget_next_prayer)
            val n = next(c)
            rv.setTextViewText(R.id.w_label, withDate(nextLabel(n)))
            if (n == null) {
                rv.setTextViewText(R.id.w_name, "افتح ميقات")
                rv.setTextViewText(R.id.w_time, "")
                rv.setViewVisibility(R.id.w_count, android.view.View.GONE)
            } else {
                rv.setTextViewText(R.id.w_name, n.name)
                rv.setTextViewText(R.id.w_time, clock12(n.show))
                rv.setViewVisibility(R.id.w_count, android.view.View.VISIBLE)
                val base = SystemClock.elapsedRealtime() + (n.at - System.currentTimeMillis())
                rv.setChronometer(R.id.w_count, base, null, true)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    rv.setChronometerCountDown(R.id.w_count, true)
                }
                // That day's prayers and sunrise: the passed ones faded, the
                // coming one in gold.
                val day = Calendar.getInstance().apply { timeInMillis = n.at }
                val same = entries(c).filter {
                    val d = Calendar.getInstance().apply { timeInMillis = it.at }
                    d.get(Calendar.DAY_OF_YEAR) == day.get(Calendar.DAY_OF_YEAR) &&
                        d.get(Calendar.YEAR) == day.get(Calendar.YEAR)
                }.take(6)
                val nameIds = intArrayOf(R.id.w_n1, R.id.w_n2, R.id.w_n3, R.id.w_n4, R.id.w_n5, R.id.w_n6)
                val timeIds = intArrayOf(R.id.w_t1, R.id.w_t2, R.id.w_t3, R.id.w_t4, R.id.w_t5, R.id.w_t6)
                for (i in 0 until 6) {
                    val e = same.getOrNull(i)
                    rv.setTextViewText(nameIds[i], e?.name ?: "")
                    rv.setTextViewText(timeIds[i], e?.let { clock12(it.show).replace(" ص", "ص").replace(" م", "م") } ?: "")
                    val passed = e != null && e.at <= System.currentTimeMillis()
                    val coming = e != null && e.at == n.at
                    rv.setTextColor(nameIds[i], if (coming) GOLD else if (passed) 0x73F7EBC6 else 0xB3F7EBC6.toInt())
                    rv.setTextColor(timeIds[i], if (coming) GOLD else if (passed) 0x80FFFFFF.toInt() else -1)
                }
            }
            rv.setOnClickPendingIntent(R.id.w_root, openApp(c, 12))
            mgr.updateAppWidget(ids, rv)
            if (n != null) redrawAt(c, staleAt(n.at))
        } catch (e: Exception) {
        }
    }

    /**
     * Redraws the widget once this prayer has passed, with no service running.
     * RTC does not wake the phone: the redraw happens when it is next awake.
     */
    private fun redrawAt(c: Context, at: Long) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = PendingIntent.getBroadcast(
            c, 13,
            Intent(c, NextPrayerWidget::class.java).setAction(NextPrayerWidget.REDRAW),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        try {
            am.setExact(AlarmManager.RTC, at, pi)
        } catch (e: SecurityException) {
            am.set(AlarmManager.RTC, at, pi)
        }
    }

    /** Re-draws everything that shows the next prayer. */
    fun refresh(c: Context) {
        updateWidgets(c)
        KeepAliveService.repost(c)
        SunriseAlert.schedule(c)
    }
}
