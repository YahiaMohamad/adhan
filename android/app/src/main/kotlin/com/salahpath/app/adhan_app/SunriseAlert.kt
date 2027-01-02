package com.salahpath.app.adhan_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build

/**
 * A gentle note at sunrise, never an alarm: an ordinary notification, silent or
 * with birdsong, so it follows the phone's silent and do-not-disturb modes.
 */
object SunriseAlert {
    const val OFF = 0
    const val SILENT = 1
    const val BIRDS = 2

    private const val PREFS = "adhan_native"
    private const val MODE = "sunrise_mode"
    private const val ID = 7100

    fun mode(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(MODE, OFF)

    fun setMode(c: Context, mode: Int) {
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putInt(MODE, mode).apply()
        schedule(c)
    }

    private fun sound(c: Context) = Uri.parse("android.resource://${c.packageName}/${R.raw.birds}")

    private fun pending(c: Context, at: Long) = PendingIntent.getBroadcast(
        c, 14,
        Intent(c, SunriseReceiver::class.java).putExtra("at", at),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    /** Arms the next sunrise, or cancels it when switched off. */
    fun schedule(c: Context) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(pending(c, 0))
        if (mode(c) == OFF) return
        val next = NextPrayer.entries(c)
            .firstOrNull { it.name == "الشروق" && it.at > System.currentTimeMillis() + 1_000 } ?: return
        val pi = pending(c, next.at)
        try {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, pi)
        } catch (e: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.at, pi)
        }
    }

    fun show(c: Context, at: Long) {
        val mode = mode(c)
        if (mode == OFF) return
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = if (mode == BIRDS) "sunrise_birds" else "sunrise_silent"
        val audio = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = if (mode == BIRDS) {
                NotificationChannel(channel, "الشروق (عصافير)", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { setSound(sound(c), audio) }
            } else {
                NotificationChannel(channel, "الشروق (صامت)", NotificationManager.IMPORTANCE_LOW)
            }
            nm.createNotificationChannel(ch)
        }
        val icon = c.resources.getIdentifier("ic_stat_adhan", "drawable", c.packageName)
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(c, channel)
        else @Suppress("DEPRECATION") Notification.Builder(c).apply {
            if (mode == BIRDS) setSound(sound(c), audio)
        }
        val open = c.packageManager.getLaunchIntentForPackage(c.packageName)
        b.setSmallIcon(if (icon != 0) icon else c.applicationInfo.icon)
            .setContentTitle("الشروق ${NextPrayer.clock12(at)}")
            .setContentText("الشمس طلعت")
            .setAutoCancel(true)
        if (open != null) {
            b.setContentIntent(PendingIntent.getActivity(c, 15, open, PendingIntent.FLAG_IMMUTABLE))
        }
        nm.notify(ID, b.build())
    }

    /** What the birds sound like, played as a notification would. */
    fun sample(c: Context) {
        try {
            RingtoneManager.getRingtone(c, sound(c))?.apply {
                audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .build()
                play()
            }
        } catch (e: Exception) {
        }
    }
}

class SunriseReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val at = intent.getLongExtra("at", 0L)
        // A phone that slept through it says nothing late.
        if (System.currentTimeMillis() - at < 15 * 60_000) SunriseAlert.show(context, at)
        SunriseAlert.schedule(context)
    }
}
