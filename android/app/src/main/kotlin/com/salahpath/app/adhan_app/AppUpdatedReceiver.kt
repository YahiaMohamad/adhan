package com.salahpath.app.adhan_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.app.Notification
import android.os.Build

/**
 * Runs right after this app has been replaced by a newer version. Opens the
 * app again by itself. Android may refuse to start an activity from the
 * background, so a short-lived notification is posted as well; tapping it
 * opens the app. Opening the app also re-arms every adhan alarm.
 */
class AppUpdatedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == "android.intent.action.QUICKBOOT_POWERON"
        ) {
            AlarmRestorer.restore(context)
            KeepAliveService.start(context)
            return
        }
        if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        AlarmRestorer.restore(context)
        KeepAliveService.start(context)

        val launch = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        try {
            context.startActivity(launch)
        } catch (e: Exception) {
            // Blocked in the background: the notification below covers it.
        }
    }
}
