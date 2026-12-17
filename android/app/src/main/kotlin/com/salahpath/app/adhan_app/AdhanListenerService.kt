package com.salahpath.app.adhan_app

import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService

/**
 * Does nothing with notifications. Android itself binds a notification
 * listener and keeps it running, which keeps this app's process alive
 * (and unfrozen) without any battery-hungry trick.
 */
class AdhanListenerService : NotificationListenerService() {
    override fun onListenerConnected() {
        Diag.log(this, "قارئ الإشعارات اتوصّل")
        KeepAliveService.start(this) // lets it drop the silent-audio fallback
        BackupTrigger.arm(this)
    }

    override fun onListenerDisconnected() {
        try {
            requestRebind(ComponentName(this, AdhanListenerService::class.java))
        } catch (e: Throwable) {
        }
    }

    companion object {
        fun isEnabled(c: Context): Boolean {
            val flat = Settings.Secure.getString(c.contentResolver, "enabled_notification_listeners") ?: return false
            return flat.split(":").any { ComponentName.unflattenFromString(it)?.packageName == c.packageName }
        }
    }
}
