package com.salahpath.app.adhan_app

import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "adhan/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Time since boot, including deep sleep. The user cannot change it.
                    "elapsedRealtime" -> result.success(SystemClock.elapsedRealtime())
                    "bootCount" -> result.success(
                        try {
                            Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT)
                        } catch (e: Exception) {
                            -1
                        }
                    )
                    "allowAlarmsInDnd" -> result.success(allowAlarmsInDnd())
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * With Do-Not-Disturb access, adds "alarms" to the DND exceptions so the
     * adhan (played on the alarm stream) always gets through.
     */
    private fun allowAlarmsInDnd(): Boolean {
        // Before Android 9 alarms always pass priority-only DND.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return true
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.isNotificationPolicyAccessGranted) return false
        return try {
            val p = nm.notificationPolicy
            val alarms = NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS
            if ((p.priorityCategories and alarms) == 0) {
                val cats = p.priorityCategories or alarms
                val updated = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    NotificationManager.Policy(
                        cats,
                        p.priorityCallSenders,
                        p.priorityMessageSenders,
                        p.suppressedVisualEffects,
                        p.priorityConversationSenders,
                    )
                } else {
                    NotificationManager.Policy(
                        cats,
                        p.priorityCallSenders,
                        p.priorityMessageSenders,
                        p.suppressedVisualEffects,
                    )
                }
                nm.notificationPolicy = updated
            }
            true
        } catch (e: Exception) {
            false
        }
    }
}
