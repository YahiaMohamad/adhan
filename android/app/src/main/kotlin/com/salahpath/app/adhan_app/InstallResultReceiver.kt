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
                    MainActivity.reportInstallFailure("مقدرتش أفتح شاشة التثبيت.")
                }
            }
            PackageInstaller.STATUS_SUCCESS -> Unit
            PackageInstaller.STATUS_FAILURE_ABORTED ->
                MainActivity.reportInstallFailure("التثبيت اتلغى.")
            PackageInstaller.STATUS_FAILURE_CONFLICT,
            PackageInstaller.STATUS_FAILURE_INCOMPATIBLE ->
                MainActivity.reportInstallFailure(
                    "الموبايل رفض التحديث لأن توقيعه مش نفس توقيع النسخة المركّبة. لازم تمسح التطبيق وتنزّله من الأول."
                )
            else -> MainActivity.reportInstallFailure(
                intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "فشل التثبيت."
            )
        }
    }
}
