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
        tick.removeCallbacksAndMessages(null)
        tick.postDelayed({ update() }, 1000)
        return START_STICKY
    }

    private val tick = Handler(Looper.getMainLooper())

    /** The next-prayer notification, or the quiet default one. */
    private fun buildNotification(): Notification {
        NextPrayer.buildNotification(this)?.let { return it }
        createChannel(this)
        val open = PendingIntent.getActivity(
            this, 1, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val icon = resources.getIdentifier("ic_stat_adhan", "drawable", packageName)
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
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
        // The silent loop keeps the processor awake all day, so it is only for
        // whoever switched protection on, not for the notification alone.
        if (isEnabled(this)) startSilence() else stopSilence()
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(7002, buildNotification())
        } catch (e: Exception) {
        }
        NextPrayer.updateWidgets(this)
        tick.removeCallbacksAndMessages(null)
        val next = NextPrayer.next(this)
        val wait = if (next != null) (NextPrayer.staleAt(next.at) - System.currentTimeMillis()).coerceIn(5_000L, 6 * 3_600_000L)
        else 3_600_000L
        tick.postDelayed({ update() }, wait)
    }

    companion object {
        @Volatile
        private var instance: KeepAliveService? = null

        /**
         * The service exists only for someone who asked for it: the protection
         * switch, or the next-prayer notification. Otherwise no notification.
         */
        private fun wanted(c: Context) = isEnabled(c) || NextPrayer.notifOn(c)

        /** The prayer list or a setting changed: redraw now. */
        fun repost(c: Context) {
            if (!wanted(c)) {
                c.stopService(Intent(c, KeepAliveService::class.java))
                return
            }
            val i = instance
            if (i != null) Handler(Looper.getMainLooper()).post { i.update() } else start(c)
        }

        private const val PREFS = "adhan_native"
        const val CHANNEL = "adhan_keepalive"

        fun createChannel(c: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
                .createNotificationChannel(
                    NotificationChannel(CHANNEL, "التطبيق شغال", NotificationManager.IMPORTANCE_MIN)
                )
        }
        private const val ON = "keepalive_on3"

        fun isEnabled(c: Context) =
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(ON, false)

        fun setEnabled(c: Context, on: Boolean) {
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(ON, on).apply()
            repost(c)
        }

        /** Starts the service if the user asked for it. Never throws. */
        fun start(c: Context) {
            if (!wanted(c)) return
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
