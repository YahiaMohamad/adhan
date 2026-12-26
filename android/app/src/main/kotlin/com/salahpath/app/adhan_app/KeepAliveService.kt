package com.salahpath.app.adhan_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.IBinder

/**
 * A tiny foreground service with one quiet, low-priority notification. A
 * process that owns a foreground service is the last one Android (and the
 * aggressive battery managers on some phones) will kill, so the adhan alarms
 * and the clock keep working all night.
 */
class KeepAliveService : Service() {
    private var silence: android.media.MediaPlayer? = null

    override fun onBind(intent: Intent?): IBinder? = null

    /**
     * Phones such as Infinix freeze any background app, alarms and all, but
     * leave an app that is playing audio alone. A looping track of pure
     * silence (no focus request, so music from other apps is not interrupted)
     * keeps this process awake so the adhan fires on time.
     */
    private fun startSilence() {
        if (silence != null) return
        try {
            val mp = android.media.MediaPlayer.create(
                this, R.raw.silence,
                android.media.AudioAttributes.Builder()
                    .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
                (getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager).generateAudioSessionId()
            )
            mp.isLooping = true
            mp.start()
            silence = mp
        } catch (e: Throwable) {
            Diag.log(this, "الصوت الصامت فشل: ${e.javaClass.simpleName}")
        }
    }

    private fun stopSilence() {
        try {
            silence?.release()
        } catch (e: Throwable) {
        }
        silence = null
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onDestroy() {
        tick.removeCallbacksAndMessages(null)
        instance = null
        stopSilence()
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Diag.log(this, "خدمة الحماية اشتغلت")
        Handler(Looper.getMainLooper()).postDelayed({ Thread { BackupTrigger.arm(this) }.start() }, 4000)
        try {
            val n = buildNotification()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(7002, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(7002, n)
            }
        } catch (e: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        // With the notification listener on, Android keeps the app alive by
        // itself and the silent audio (which costs battery) is not needed.
        startSilence() // keeps phones that freeze background apps from missing the adhan
        tick.removeCallbacksAndMessages(null)
        tick.postDelayed({ update() }, 1000)
        return START_STICKY
    }

    private val tick = Handler(Looper.getMainLooper())

    /** The next-prayer notification, or the quiet default one. */
    private fun buildNotification(): Notification {
        NextPrayer.buildNotification(this)?.let { return it }
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel("adhan_keepalive", "التطبيق شغال", NotificationManager.IMPORTANCE_MIN)
            )
        }
        val open = PendingIntent.getActivity(
            this, 1, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val icon = resources.getIdentifier("ic_stat_adhan", "drawable", packageName)
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, "adhan_keepalive")
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return b.setSmallIcon(if (icon != 0) icon else applicationInfo.icon)
            .setContentTitle("ميقات شغّال")
            .setOngoing(true)
            .setContentIntent(open)
            .build()
    }

    /** Swaps in the current notification and plans the next swap for when the prayer passes. */
    private fun update() {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(7002, buildNotification())
        } catch (e: Exception) {
        }
        NextPrayer.updateWidgets(this)
        tick.removeCallbacksAndMessages(null)
        val next = NextPrayer.next(this)
        val wait = if (next != null) (next.at - System.currentTimeMillis() + 3000).coerceIn(5_000L, 6 * 3_600_000L)
        else 3_600_000L
        tick.postDelayed({ update() }, wait)
    }

    companion object {
        @Volatile
        private var instance: KeepAliveService? = null

        /** The prayer list or the setting changed: redraw now. */
        fun repost(c: Context) {
            val i = instance
            if (i != null) Handler(Looper.getMainLooper()).post { i.update() } else start(c)
        }

        private const val PREFS = "adhan_native"
        private const val ON = "keepalive_on2"

        fun isEnabled(c: Context) =
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(ON, true)

        fun setEnabled(c: Context, on: Boolean) {
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(ON, on).apply()
            if (on) start(c) else c.stopService(Intent(c, KeepAliveService::class.java))
        }

        /** Starts the service unless the user switched it off. Never throws. */
        fun start(c: Context) {
            if (!isEnabled(c)) return
            try {
                val i = Intent(c, KeepAliveService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) c.startForegroundService(i)
                else c.startService(i)
            } catch (e: Exception) {
                // Not allowed from the background right now; next launch retries.
            }
        }
    }
}
