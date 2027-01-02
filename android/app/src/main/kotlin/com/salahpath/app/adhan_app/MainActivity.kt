package com.salahpath.app.adhan_app

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

class MainActivity : FlutterActivity() {

    companion object {
        /** Set while the Flutter side is alive; used by [InstallResultReceiver]. */
        @JvmStatic
        var installFailureListener: ((String) -> Unit)? = null

        /** The same for one of our other apps; a null message means it went in. */
        @JvmStatic
        var familyListener: ((String, String?) -> Unit)? = null

        @JvmStatic
        fun reportInstallFailure(message: String) {
            installFailureListener?.invoke(message)
        }
    }

    private lateinit var channel: MethodChannel
    private var preview: MediaPlayer? = null

    /** True while the adhan rings on screen: a volume key then stops it. */
    private var ringing = false

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val k = event.keyCode
        if (ringing && (k == KeyEvent.KEYCODE_VOLUME_UP || k == KeyEvent.KEYCODE_VOLUME_DOWN ||
                    k == KeyEvent.KEYCODE_VOLUME_MUTE)
        ) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                channel.invokeMethod("volumeKey", null)
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "adhan/system")
        installFailureListener = { msg -> channel.invokeMethod("installFailed", msg) }
        familyListener = { app, msg ->
            channel.invokeMethod("familyInstall", mapOf("package" to app, "message" to msg))
        }
        channel.setMethodCallHandler { call, result ->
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
                // Staying alive on phones with aggressive battery managers.
                "openAutoStart" -> result.success(openAutoStart())
                "openAppDetails" -> result.success(
                    openSettings(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, true)
                )
                "openCleanWhitelist" -> result.success(openCleanWhitelist())
                "openBatteryList" -> result.success(
                    openSettings(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                )
                "setSchedule" -> {
                    NextPrayer.save(this, call.arguments as? String ?: "[]")
                    NextPrayer.refresh(this)
                    result.success(true)
                }
                "openKeepAliveChannel" -> result.success(openKeepAliveChannel())
                "nextNotifOn" -> result.success(NextPrayer.notifOn(this))
                "setNextNotif" -> {
                    NextPrayer.setNotifOn(this, (call.arguments as? Boolean) == true)
                    NextPrayer.refresh(this)
                    result.success(true)
                }
                "pinWidget" -> result.success(pinWidget())
                "installedVersion" -> result.success(installedVersion(call.arguments as String))
                "apkPackage" -> {
                    val path = call.arguments as String
                    Thread {
                        val name = packageManager.getPackageArchiveInfo(path, 0)?.packageName
                        runOnUiThread { result.success(name) }
                    }.start()
                }
                "openApp" -> {
                    packageManager.getLaunchIntentForPackage(call.arguments as String)?.let { startActivity(it) }
                    result.success(true)
                }
                "openUrl" -> {
                    val url = call.arguments as String
                    result.success(url.startsWith("https://") && try {
                        startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)))
                        true
                    } catch (e: Exception) {
                        false
                    })
                }
                "appInfo" -> {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode
                    else @Suppress("DEPRECATION") info.versionCode.toLong()
                    result.success(
                        mapOf(
                            // Split APKs add 1000-4000 per CPU type to the build number.
                            "code" to (code % 1000).toString(),
                            "device" to "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}"
                        )
                    )
                }
                "takeUsage" -> result.success(Usage.take(this))
                "phoneId" -> Thread {
                    val id = FamilyId.get(applicationContext)
                    runOnUiThread { result.success(id) }
                }.start()
                "pickImage" -> pickImage(result)
                "shrinkImage" -> {
                    val png = call.arguments as ByteArray
                    Thread {
                        val text = Usage.shrink(png)
                        runOnUiThread { result.success(text) }
                    }.start()
                }
                "googleSignIn" -> GoogleAccount.signIn(this, call.arguments as? String ?: "", result)
                "googleSignOut" -> {
                    GoogleAccount.signOut(this)
                    result.success(true)
                }
                "keepAliveOn" -> result.success(KeepAliveService.isEnabled(this))
                "setKeepAlive" -> {
                    KeepAliveService.setEnabled(this, (call.arguments as? Boolean) == true)
                    result.success(true)
                }
                "keepAliveSync" -> {
                    KeepAliveService.start(this)
                    result.success(KeepAliveService.isEnabled(this))
                }
                "syncClockAlarms" -> {
                    val a = call.arguments as Map<*, *>
                    val list = (a["items"] as? List<*>)?.mapNotNull { m ->
                        val x = m as? Map<*, *> ?: return@mapNotNull null
                        ClockAlarms.Item(
                            x["key"] as String, (x["hour"] as Number).toInt(),
                            (x["minute"] as Number).toInt(), x["label"] as String,
                            x["fajr"] as? Boolean ?: false
                        )
                    } ?: emptyList()
                    Thread {
                        val n = try {
                            runOnUiThread {
                                ClockAlarms.sync(this, list, a["normal"] as? String, a["fajr"] as? String)
                            }
                            list.size
                        } catch (e: Throwable) {
                            0
                        }
                        runOnUiThread { result.success(n) }
                    }.start()
                }
                "armBackup" -> {
                    Thread { BackupTrigger.arm(this) }.start()
                    result.success(true)
                }
                "diagReport" -> result.success(Diag.report(this))
                "diagClear" -> {
                    Diag.clear(this)
                    result.success(true)
                }
                "setRinging" -> {
                    ringing = (call.arguments as? Boolean) == true
                    result.success(true)
                }

                // The alarm stream volume: what the adhan will actually use.
                "alarmVolume" -> {
                    val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                    result.success(
                        mapOf(
                            "current" to am.getStreamVolume(AudioManager.STREAM_ALARM),
                            "max" to am.getStreamMaxVolume(AudioManager.STREAM_ALARM),
                        )
                    )
                }
                "openSoundSettings" -> result.success(openSettings(Settings.ACTION_SOUND_SETTINGS))

                // Android 14+: full-screen notifications (the screen turning on
                // over the lock screen) can be switched off per app.
                "fullScreenIntentGranted" -> result.success(fullScreenIntentGranted())
                "openFullScreenIntentSettings" -> result.success(openFullScreenIntentSettings())

                // Preview on the SAME audio stream the adhan alarm uses, so the
                // volume the user hears is the volume the adhan will have.
                "previewStart" -> startPreview(call.argument<String>("source"), result)
                "previewStop" -> {
                    stopPreview()
                    result.success(true)
                }

                // In-app update.
                "appVersion" -> result.success(
                    try {
                        packageManager.getPackageInfo(packageName, 0).versionName ?: ""
                    } catch (e: Exception) {
                        ""
                    }
                )
                "canInstallPackages" -> result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()
                )
                "openInstallSettings" -> result.success(
                    try {
                        startActivity(
                            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                                .setData(Uri.parse("package:$packageName"))
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        true
                    } catch (e: Exception) {
                        false
                    }
                )
                "installApk" -> installApk(
                    call.argument<String>("path"), call.argument<String>("package"), result
                )
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Hands the downloaded APK to Android's package installer. Android itself
     * checks that it is signed with the same key as the installed app, so a
     * tampered file cannot replace it.
     */
    /** The settings page of the "ميقات شغّال" notification alone. */
    private fun openKeepAliveChannel(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        KeepAliveService.createChannel(this)
        return try {
            startActivity(
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    .putExtra(Settings.EXTRA_CHANNEL_ID, KeepAliveService.CHANNEL)
            )
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun installedVersion(name: String): Long = try {
        val info = packageManager.getPackageInfo(name, 0)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode
        else @Suppress("DEPRECATION") info.versionCode.toLong()
    } catch (e: PackageManager.NameNotFoundException) {
        0L
    }

    private fun installApk(path: String?, app: String?, result: MethodChannel.Result) {
        if (path.isNullOrEmpty()) {
            result.success(false)
            return
        }
        Thread {
            var ok = false
            try {
                val file = File(path)
                val installer = packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                params.setAppPackageName(app ?: packageName)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    // Android 12+: no extra tap when it is allowed to update silently.
                    params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
                }
                val id = installer.createSession(params)
                val session = installer.openSession(id)
                try {
                    FileInputStream(file).use { input ->
                        session.openWrite("adhan.apk", 0, file.length()).use { out ->
                            input.copyTo(out)
                            session.fsync(out)
                        }
                    }
                    var flags = PendingIntent.FLAG_UPDATE_CURRENT
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) flags = flags or PendingIntent.FLAG_MUTABLE
                    val pending = PendingIntent.getBroadcast(
                        this, id,
                        Intent(this, InstallResultReceiver::class.java)
                            .putExtra(InstallResultReceiver.APP, app),
                        flags
                    )
                    session.commit(pending.intentSender)
                    ok = true
                } catch (e: Exception) {
                    session.abandon()
                } finally {
                    session.close()
                }
            } catch (e: Exception) {
                ok = false
            }
            runOnUiThread { result.success(ok) }
        }.start()
    }

    override fun onDestroy() {
        installFailureListener = null
        familyListener = null
        stopPreview()
        super.onDestroy()
    }

    private fun startPreview(source: String?, result: MethodChannel.Result) {
        stopPreview()
        if (source.isNullOrEmpty()) {
            result.success(false)
            return
        }
        var answered = false
        fun answer(ok: Boolean) {
            if (!answered) {
                answered = true
                result.success(ok)
            }
        }
        try {
            val mp = MediaPlayer()
            preview = mp
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            mp.setDataSource(source) // a file path or an https URL
            mp.setOnPreparedListener {
                // The phone's volume keys now change the alarm volume.
                volumeControlStream = AudioManager.STREAM_ALARM
                it.start()
                answer(true)
            }
            mp.setOnCompletionListener {
                stopPreview()
                channel.invokeMethod("previewEnded", null)
            }
            mp.setOnErrorListener { _, _, _ ->
                val wasAnswered = answered
                stopPreview()
                answer(false)
                if (wasAnswered) channel.invokeMethod("previewEnded", null)
                true
            }
            mp.prepareAsync()
        } catch (e: Exception) {
            stopPreview()
            answer(false)
        }
    }

    private fun stopPreview() {
        try {
            preview?.release()
        } catch (e: Exception) {
            // already released
        }
        preview = null
        volumeControlStream = AudioManager.USE_DEFAULT_STREAM_TYPE
    }

    private fun openSettings(action: String, withPackage: Boolean = false): Boolean = try {
        val i = Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (withPackage) i.data = Uri.parse("package:$packageName")
        startActivity(i)
        true
    } catch (e: Exception) {
        false
    }

    private fun openCleanWhitelist(): Boolean {
        val pages = listOf(
            "com.transsion.phonemaster" to "com.cyin.himgr.whitelist.view.WhiteListActivity",
            "com.transsion.phonemaster" to "com.cyin.himgr.widget.activity.WhiteListActivity",
            "com.transsion.phonemanager" to "com.cyin.himgr.whitelist.view.WhiteListActivity",
            "com.miui.securitycenter" to "com.miui.powercenter.PowerSettings",
            "com.huawei.systemmanager" to "com.huawei.systemmanager.optimize.process.ProtectActivity",
        )
        for ((pkg, cls) in pages) {
            try {
                startActivity(Intent().setClassName(pkg, cls).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (e: Exception) {
            }
        }
        for (pkg in listOf("com.transsion.phonemaster", "com.transsion.phonemanager",
            "com.miui.securitycenter", "com.huawei.systemmanager")) {
            try {
                val i = packageManager.getLaunchIntentForPackage(pkg) ?: continue
                startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (e: Exception) {
            }
        }
        return openSettings(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, true)
    }

    /**
     * The "auto-start" / "background activity" screen of the phone maker's own
     * battery manager (Infinix/Tecno/itel, Xiaomi, Oppo/Realme, Vivo, Huawei,
     * Samsung). The first one this phone has opens; otherwise the app's
     * details page does.
     */
    private fun openAutoStart(): Boolean {
        val targets = listOf(
            // Transsion: Infinix, Tecno, itel
            "com.transsion.phonemaster" to "com.cyin.himgr.autostart.AutoStartActivity",
            "com.transsion.phonemanager" to "com.cyin.himgr.autostart.AutoStartActivity",
            "com.transsion.phonemaster" to "com.cyin.himgr.whitelist.view.WhiteListActivity",
            "com.transsion.phonemaster" to "com.cyin.himgr.MainActivity",
            "com.itel.autostart" to "com.itel.autostart.AutostartActivity",
            // Xiaomi / Redmi / Poco
            "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
            // Oppo / Realme / OnePlus
            "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
            "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
            "com.oppo.safe" to "com.oppo.safe.permission.startup.StartupAppListActivity",
            // Vivo / iQOO
            "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity",
            // Huawei / Honor
            "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
            "com.huawei.systemmanager" to "com.huawei.systemmanager.optimize.process.ProtectActivity",
            // Samsung
            "com.samsung.android.lool" to "com.samsung.android.sm.battery.ui.BatteryActivity",
            "com.samsung.android.lool" to "com.samsung.android.sm.ui.battery.BatteryActivity",
        )
        for ((pkg, cls) in targets) {
            try {
                startActivity(
                    Intent().setClassName(pkg, cls).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                return true
            } catch (e: Exception) {
                // not this phone: try the next one
            }
        }
        return openSettings(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, true)
    }

    private fun fullScreenIntentGranted(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.canUseFullScreenIntent()
    }

    private fun openFullScreenIntentSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        return try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
                    .setData(Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            true
        } catch (e: Exception) {
            false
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

    /** Asks Android to put the widget on the home screen (one confirmation tap). */
    private fun pinWidget(): Boolean {
        return try {
            val mgr = android.appwidget.AppWidgetManager.getInstance(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && mgr.isRequestPinAppWidgetSupported) {
                val asked = mgr.requestPinAppWidget(ComponentName(this, NextPrayerWidget::class.java), null, null)
                android.util.Log.i("MiqatPin", "asked=$asked")
                asked
            } else {
                android.util.Log.i("MiqatPin", "unsupported")
                false
            }
        } catch (e: Exception) {
            android.util.Log.w("MiqatPin", e)
            false
        }
    }

    private var imageResult: MethodChannel.Result? = null

    /** The system picker, for the screenshot attached to feedback. */
    private fun pickImage(result: MethodChannel.Result) {
        imageResult?.success(null)
        imageResult = result
        try {
            val intent = Intent(Intent.ACTION_GET_CONTENT).setType("image/*")
                .addCategory(Intent.CATEGORY_OPENABLE)
            startActivityForResult(intent, PICK_IMAGE)
        } catch (e: Exception) {
            imageResult = null
            result.success(null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_IMAGE) return
        val result = imageResult ?: return
        imageResult = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        Thread {
            val text = Usage.shrink(this, uri)
            runOnUiThread { result.success(text) }
        }.start()
    }

    private val PICK_IMAGE = 4711

}
