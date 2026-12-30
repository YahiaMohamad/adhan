package com.salahpath.app.adhan_app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Base64
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** What Insider (Dart) needs from the phone side. */
object Usage {
    /** Counted here because adhans ring while the app is closed. */
    fun add(c: Context, name: String) {
        val day = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val p = c.getSharedPreferences("adhan_usage", Context.MODE_PRIVATE)
        p.edit().putInt("$day|$name", p.getInt("$day|$name", 0) + 1).apply()
    }

    fun take(c: Context): String {
        val p = c.getSharedPreferences("adhan_usage", Context.MODE_PRIVATE)
        val out = JSONObject()
        for ((k, v) in p.all) if (v is Int) out.put(k, v)
        p.edit().clear().apply()
        return out.toString()
    }

    /** A screenshot shrunk to a JPEG small enough for the feedback document. */
    /** The screen the person was on, as the same small JPEG. */
    fun shrink(png: ByteArray): String? = try {
        encode(BitmapFactory.decodeByteArray(png, 0, png.size)!!)
    } catch (e: Exception) {
        null
    }

    private fun encode(source: Bitmap): String {
        var bitmap = source
        var quality = 80
        while (true) {
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, quality, out)
            val text = Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
            if (text.length <= 700_000) return text
            if (quality > 45) quality -= 15
            else bitmap = Bitmap.createScaledBitmap(bitmap, bitmap.width * 3 / 4, bitmap.height * 3 / 4, true)
        }
    }

    fun shrink(c: Context, uri: Uri): String? = try {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        c.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 1600) sample *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        var bitmap = c.contentResolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it, null, options)!! }
        encode(bitmap)
    } catch (e: Exception) {
        null
    }
}
