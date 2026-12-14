package com.mstudio.irecorder

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.CallLog
import android.telecom.PhoneAccountHandle
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager

/**
 * Auto-redial of a scheduled call that was not answered (busy, rejected, no answer, switched off).
 *
 * iRecorder is not the dialer, so it is not told why a call ended. It watches the phone line after it places
 * a scheduled call, and when the call ends it reads the newest call-log row (READ_CALL_LOG): an outgoing call
 * to that number with a duration of 0 was not answered. Busy and no-answer cannot be told apart, and a call
 * the user hangs up while it rings also has duration 0. Only calls placed by the scheduler are redialled.
 * After the gap (default 10 s) the call is placed again, up to the number of tries (default 3).
 */
object Redial {
    private const val NOTIF = 1490
    private const val TAG = "Redial"
    private const val WATCH_MAX_MS = 10 * 60 * 1000L

    private val main = Handler(Looper.getMainLooper())
    private val executor = java.util.concurrent.Executor { main.post(it) }

    private var number: String? = null
    private var handle: PhoneAccountHandle? = null
    private var speaker = false
    private var attempt = 0 // redials already placed for [number]
    private var waiting = false
    private var watching = false
    private var sawOffhook = false
    private var startedAt = 0L
    private var tel: TelephonyManager? = null
    private var ctx: Context? = null

    private fun digits(n: String) = n.filter { it.isDigit() }.takeLast(10)

    private val listener = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
        override fun onCallStateChanged(state: Int) {
            if (state == TelephonyManager.CALL_STATE_OFFHOOK) sawOffhook = true
            if (state == TelephonyManager.CALL_STATE_IDLE && sawOffhook) {
                val c = ctx ?: return
                stopWatching()
                // Give the call log a moment to write the row.
                main.postDelayed({ onEnded(c) }, 1500)
            }
        }
    }

    /** Called right after the scheduler placed a call. */
    fun watch(context: Context, num: String, h: PhoneAccountHandle?, spk: Boolean) {
        if (!Prefs.redialOn(context)) return
        val c = context.applicationContext
        ctx = c
        if (number == null || digits(number!!) != digits(num)) attempt = 0
        number = num
        handle = h
        speaker = spk
        waiting = false
        startedAt = System.currentTimeMillis()
        sawOffhook = false
        main.post {
            stopWatching()
            tel = c.getSystemService(TelephonyManager::class.java)
            try {
                tel?.registerTelephonyCallback(executor, listener)
                watching = true
                main.postDelayed({ if (watching) { AppLog.i(TAG, "call never started, stop watching"); stopWatching() } }, WATCH_MAX_MS)
            } catch (_: SecurityException) {
                AppLog.i(TAG, "phone permission missing")
            }
        }
    }

    private fun stopWatching() {
        if (!watching) return
        try {
            tel?.unregisterTelephonyCallback(listener)
        } catch (_: Exception) {
        }
        watching = false
    }

    private fun onEnded(c: Context) {
        val num = number ?: return
        val answered = lastCallAnswered(c, num)
        AppLog.i(TAG, "ended answered=$answered attempt=$attempt")
        if (answered != false || !Prefs.redialOn(c) || isEmergency(c, num)) {
            reset(c)
            return
        }
        val tries = Prefs.redialTries(c)
        if (attempt >= tries) {
            notifyGaveUp(c, num, tries)
            number = null
            attempt = 0
            return
        }
        val at = System.currentTimeMillis() + Prefs.redialGapSec(c) * 1000L
        waiting = true
        Alarms.setExact(c, at, pi(c, ScheduledReceiver.ACTION_REDIAL, 0))
        notifyWaiting(c, num, at, attempt + 1, tries)
    }

    /** true = answered, false = not answered, null = cannot tell (no permission or no row). */
    private fun lastCallAnswered(c: Context, num: String): Boolean? = try {
        c.contentResolver.query(
            CallLog.Calls.CONTENT_URI,
            arrayOf(CallLog.Calls.NUMBER, CallLog.Calls.TYPE, CallLog.Calls.DURATION, CallLog.Calls.DATE),
            "${CallLog.Calls.DATE} >= ?", arrayOf((startedAt - 5000).toString()), "${CallLog.Calls.DATE} DESC"
        )?.use { cur ->
            var result: Boolean? = null
            while (cur.moveToNext()) {
                if (cur.getInt(1) != CallLog.Calls.OUTGOING_TYPE) continue
                if (digits(cur.getString(0) ?: "") != digits(num)) continue
                result = cur.getLong(2) > 0
                break
            }
            result
        }
    } catch (_: SecurityException) {
        null
    }

    fun fire(context: Context) {
        if (!waiting) return
        waiting = false
        val num = number ?: return
        attempt++
        context.getSystemService(NotificationManager::class.java).cancel(NOTIF)
        AppLog.i(TAG, "redial attempt=$attempt")
        ScheduledCalls.placeCall(context, num, null, speaker, handle)
    }

    fun cancel(context: Context) = reset(context)

    private fun reset(context: Context) {
        waiting = false
        number = null
        attempt = 0
        stopWatching()
        context.getSystemService(AlarmManager::class.java).cancel(pi(context, ScheduledReceiver.ACTION_REDIAL, 0))
        context.getSystemService(NotificationManager::class.java).cancel(NOTIF)
    }

    private fun isEmergency(c: Context, n: String): Boolean = try {
        c.getSystemService(TelephonyManager::class.java).isEmergencyNumber(n)
    } catch (_: Exception) {
        false
    }

    private fun pi(c: Context, act: String, slot: Int) = PendingIntent.getBroadcast(
        c, 1490 * 8 + slot, Intent(c, ScheduledReceiver::class.java).setAction(act),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    private fun label(c: Context, num: String): String = ScheduledCalls.list(c).firstOrNull { digits(it.optString("number")) == digits(num) }
        ?.optString("name")?.takeIf { it.isNotBlank() } ?: num

    private fun notifyWaiting(c: Context, num: String, at: Long, n: Int, tries: Int) {
        ScheduledCalls.createChannels(c)
        val b = Notification.Builder(c, ScheduledCalls.CH_REDIAL)
            .setSmallIcon(R.drawable.ic_rec)
            .setContentTitle("Calling ${label(c, num)} again")
            .setContentText("Not answered · try $n of $tries")
            .setCategory(Notification.CATEGORY_CALL)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setWhen(at)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .setTimeoutAfter(at - System.currentTimeMillis() + 5000)
            .addAction(Notification.Action.Builder(null, "Call now", pi(c, ScheduledReceiver.ACTION_REDIAL, 1)).build())
            .addAction(Notification.Action.Builder(null, "Cancel", pi(c, ScheduledReceiver.ACTION_REDIAL_CANCEL, 2)).build())
        c.getSystemService(NotificationManager::class.java).notify(NOTIF, b.build())
    }

    private fun notifyGaveUp(c: Context, num: String, tries: Int) {
        ScheduledCalls.createChannels(c)
        val b = Notification.Builder(c, ScheduledCalls.CH_REDIAL)
            .setSmallIcon(R.drawable.ic_rec)
            .setContentTitle("${label(c, num)} did not answer")
            .setContentText("Tried $tries more ${if (tries == 1) "time" else "times"}")
            .setAutoCancel(true)
        c.getSystemService(NotificationManager::class.java).notify(NOTIF, b.build())
    }
}
