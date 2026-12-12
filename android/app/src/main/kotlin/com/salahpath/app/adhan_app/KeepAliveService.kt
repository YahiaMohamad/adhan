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
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Diag.log(this, "خدمة الحماية اشتغلت")
        Handler(Looper.getMainLooper()).postDelayed({ Thread { BackupTrigger.arm(this) }.start() }, 4000)
        try {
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
            val n = b.setSmallIcon(if (icon != 0) icon else applicationInfo.icon)
                .setContentTitle("أذان شغّال")
                .setContentText("مواعيد الأذان متظبطة")
                .setOngoing(true)
                .setContentIntent(open)
                .build()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(7002, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(7002, n)
            }
        } catch (e: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    companion object {
        private const val PREFS = "adhan_native"
        private const val OFF = "keepalive_off"

        fun isEnabled(c: Context) =
            !c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(OFF, false)

        fun setEnabled(c: Context, on: Boolean) {
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(OFF, !on).apply()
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
