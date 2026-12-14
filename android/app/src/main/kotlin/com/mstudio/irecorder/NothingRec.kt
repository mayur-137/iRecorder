package com.mstudio.irecorder

import android.app.ActivityOptions
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.Uri
import android.os.Bundle

/**
 * Starts / stops Nothing Recorder's internal (system audio) recording. Nothing Recorder is a system
 * app with CAPTURE_AUDIO_OUTPUT, so it hears the other side of a call, which a normal app cannot.
 *
 * Start: ask Nothing's quick-record card provider for the card's tap action (a PendingIntent owned by
 * Nothing Recorder) and send it. Stop: the "Save" broadcast Nothing Recorder's own notification uses.
 * Needs com.nothing.permission.BIND_CARD_SERVICE (normal permission) + <queries> for the package.
 */
object NothingRec {
    const val PKG = "com.nothing.soundrecorder"
    private const val TAG = "NothingRec"
    private val CARD = Uri.parse("content://com.nothing.soundrecorder.widget.quick_record")
    private const val CARD_ID = 91
    private const val SAVE = "com.nothing.soundrecorder.SAVE.AUDIO_SOURCE.SYSTEM"

    fun installed(c: Context) = try {
        c.packageManager.getPackageInfo(PKG, 0); true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    fun version(c: Context): String = try {
        c.packageManager.getPackageInfo(PKG, 0).versionName ?: "?"
    } catch (_: Exception) {
        "-"
    }

    /** How many audio recordings are running on the phone (any app); -1 if unknown. */
    private fun activeRecordings(c: Context): Int = try {
        c.getSystemService(AudioManager::class.java).activeRecordingConfigurations.size
    } catch (_: Exception) {
        -1
    }

    /**
     * True when Android silences a call-audio capture (VOICE_COMMUNICATION for internet calls, other call
     * sources for SIM calls). The calling app's own capture is never silenced, so a silenced one is Nothing
     * Recorder's microphone half. Every capture is written to the log to see which one it was.
     */
    fun micSilenced(c: Context): Boolean = try {
        val all = c.getSystemService(AudioManager::class.java).activeRecordingConfigurations
        all.forEach { AppLog.i(TAG, "capture source=${it.clientAudioSource} silenced=${it.isClientSilenced}") }
        all.any { it.isClientSilenced && it.clientAudioSource != 1999 /* hotword detection */ }
    } catch (_: Exception) {
        true
    }

    /**
     * Blocking: call from a worker thread. Returns true only when a new audio recording is seen
     * running after the press, so a silent failure is reported instead of assumed.
     */
    fun start(c: Context): Boolean {
        val app = c.applicationContext
        if (!installed(app)) {
            AppLog.i(TAG, "Nothing Recorder not installed")
            return false
        }
        val before = activeRecordings(app)
        if (!press(app)) return false
        try {
            Thread.sleep(2500)
        } catch (_: InterruptedException) {
        }
        val after = activeRecordings(app)
        AppLog.i(TAG, "recordings before=$before after=$after")
        return after > before
    }

    fun stop(c: Context) {
        try {
            c.applicationContext.sendBroadcast(Intent(SAVE).setPackage(PKG))
            AppLog.i(TAG, "save sent")
        } catch (e: Exception) {
            AppLog.i(TAG, "save failed: $e")
        }
    }

    private fun press(c: Context): Boolean {
        val record = Intent("com.nothing.soundrecorder.action.INTERNAL_RECORD")
            .setPackage(PKG)
            .putExtra("widget_record_source", 1)
            .putExtra("widget_id", CARD_ID)
        val req = Bundle().apply {
            putParcelable("intent", record)
            putInt("intentType", 2) // 2 = foreground service PendingIntent, works from the background
            putInt("requestCode", CARD_ID)
            putInt("flags", PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        val b = try {
            c.contentResolver.call(CARD, "getPendingIntent", CARD_ID.toString(), req)
        } catch (e: Exception) {
            AppLog.i(TAG, "card call failed: $e")
            return false
        }
        @Suppress("DEPRECATION")
        val pi = b?.getParcelable("remotePendingIntent") as? PendingIntent
        if (pi == null) {
            AppLog.i(TAG, "card gave no PendingIntent, keys=${b?.keySet()}")
            return false
        }
        return try {
            val opts = ActivityOptions.makeBasic()
                .setPendingIntentBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
                .toBundle()
            pi.send(c, 0, null, null, null, null, opts)
            true
        } catch (e: Exception) {
            AppLog.i(TAG, "send failed: $e")
            false
        }
    }
}
