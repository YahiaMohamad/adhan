package com.salahpath.app.adhan_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build

/**
 * Receives the system installer's progress for an in-app update.
 * - needs the user's tap: opens the system "Update" screen;
 * - success: the app is replaced and restarted by [AppUpdatedReceiver];
 * - anything else: tells the Flutter side so it can show the reason.
 */
class InstallResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Set when what is being installed is one of our other apps.
        val app = intent.getStringExtra(APP)
        fun fail(message: String) {
            if (app == null) MainActivity.reportInstallFailure(message)
            else MainActivity.familyListener?.invoke(app, message)
        }
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirm: Intent? = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                try {
                    if (confirm == null) throw IllegalStateException("no confirmation screen")
                    context.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (e: Exception) {
                    fail("مقدرتش أفتح شاشة التثبيت.")
                }
            }
            PackageInstaller.STATUS_SUCCESS ->
                if (app != null) MainActivity.familyListener?.invoke(app, null)
            PackageInstaller.STATUS_FAILURE_ABORTED ->
                // Cancelling another app's install needs no message.
                if (app == null) fail("التثبيت اتلغى.")
            PackageInstaller.STATUS_FAILURE_CONFLICT,
            PackageInstaller.STATUS_FAILURE_INCOMPATIBLE ->
                fail(
                    "التحديث مينفعش يتركّب فوق النسخة الحالية. امسح التطبيق ونزّله من أول وجديد."
                )
            else -> fail(
                intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "التثبيت منفعش."
            )
        }
    }

    companion object {
        const val APP = "family_app"
    }
}
