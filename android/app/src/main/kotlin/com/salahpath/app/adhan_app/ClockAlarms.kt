package com.salahpath.app.adhan_app

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.AlarmClock
import android.provider.MediaStore
import java.io.File

/**
 * Some phones freeze a background app so hard that none of its alarms reach it
 * until it is opened by hand. The phone's own Clock app is never frozen, so
 * the next day and a half of adhans are also placed there, once each, with the
 * adhan recording as the ringtone.
 */
object ClockAlarms {
    private const val PREFS = "adhan_clock"
    private const val CREATED = "created"

    class Item(val key: String, val hour: Int, val minute: Int, val label: String, val fajr: Boolean)

    fun sync(activity: Activity, items: List<Item>, normalPath: String?, fajrPath: String?): Int {
        if (!activity.hasWindowFocus()) return 0 // a background app may not start activities
        val prefs = activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val created = (prefs.getStringSet(CREATED, emptySet()) ?: emptySet()).toMutableSet()
        val now = System.currentTimeMillis() / 60_000
        // Forget old keys (key format: "<epochMinute>:<n>").
        created.removeAll { (it.substringBefore(':').toLongOrNull() ?: 0L) < now - 60 }

        val normalUri = ringtoneFor(activity, normalPath)
        val fajrUri = ringtoneFor(activity, fajrPath) ?: normalUri
        val todo = items.filter { it.key !in created }.take(10)
        val handler = Handler(Looper.getMainLooper())
        var made = 0
        todo.forEachIndexed { index, item ->
            handler.postDelayed({
                try {
                    val i = Intent(AlarmClock.ACTION_SET_ALARM)
                        .putExtra(AlarmClock.EXTRA_HOUR, item.hour)
                        .putExtra(AlarmClock.EXTRA_MINUTES, item.minute)
                        .putExtra(AlarmClock.EXTRA_MESSAGE, item.label)
                        .putExtra(AlarmClock.EXTRA_SKIP_UI, true)
                        .putExtra(AlarmClock.EXTRA_VIBRATE, true)
                    val uri = if (item.fajr) fajrUri else normalUri
                    if (uri != null) i.putExtra(AlarmClock.EXTRA_RINGTONE, uri.toString())
                    activity.startActivity(i)
                    created.add(item.key)
                    prefs.edit().putStringSet(CREATED, created.toSet()).apply()
                    made++
                    Diag.log(activity, "حطيت منبه في الساعة: ${item.label} ${item.hour}:${"%02d".format(item.minute)}")
                } catch (e: Throwable) {
                    Diag.log(activity, "منبه الساعة فشل: ${e.javaClass.simpleName}")
                }
            }, 250L * index)
        }
        return todo.size
    }

    /** Puts the recording where the Clock app may read it (Alarms/Adhan). */
    private fun ringtoneFor(c: Context, path: String?): Uri? {
        if (path == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        return try {
            val file = File(path)
            if (!file.exists()) return null
            val prefs = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val cacheKey = "rt:${file.name}:${file.length()}"
            prefs.getString(cacheKey, null)?.let { return Uri.parse(it) }
            val values = ContentValues().apply {
                put(MediaStore.Audio.Media.DISPLAY_NAME, "adhan-${file.name}")
                put(MediaStore.Audio.Media.TITLE, "أذان ${file.nameWithoutExtension}")
                put(MediaStore.Audio.Media.MIME_TYPE, "audio/mpeg")
                put(MediaStore.Audio.Media.RELATIVE_PATH, Environment.DIRECTORY_ALARMS + "/Adhan")
                put(MediaStore.Audio.Media.IS_ALARM, 1)
            }
            val uri = c.contentResolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values) ?: return null
            c.contentResolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out) } }
            prefs.edit().putString(cacheKey, uri.toString()).apply()
            uri
        } catch (e: Throwable) {
            Diag.log(c, "نسخ الصوت لتطبيق الساعة فشل: ${e.javaClass.simpleName}")
            null
        }
    }
}
