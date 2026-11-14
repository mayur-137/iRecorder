package com.mstudio.irecorder

import android.content.Context
import android.util.Log
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Small file log so detection / trigger problems can be read inside the app (no PC needed). */
object AppLog {
    private const val MAX_BYTES = 512 * 1024
    private var file: File? = null
    private val fmt = SimpleDateFormat("MM-dd HH:mm:ss.SSS", Locale.US)

    fun init(c: Context) {
        if (file == null) file = File(c.applicationContext.filesDir, "irecorder.log")
    }

    @Synchronized
    fun i(tag: String, msg: String) {
        Log.i("iRec/$tag", msg)
        val f = file ?: return
        try {
            if (f.length() > MAX_BYTES) f.writeText(f.readText().takeLast(MAX_BYTES / 2))
            f.appendText("${fmt.format(Date())}  $tag  $msg\n")
        } catch (_: Exception) {
        }
    }

    @Synchronized
    fun tail(lines: Int = 200): String = try {
        file?.takeIf { it.exists() }?.readLines()?.takeLast(lines)?.joinToString("\n") ?: ""
    } catch (_: Exception) {
        ""
    }

    @Synchronized
    fun clear() {
        try {
            file?.writeText("")
        } catch (_: Exception) {
        }
    }
}
