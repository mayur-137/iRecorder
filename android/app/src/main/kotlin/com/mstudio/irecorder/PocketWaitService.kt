package com.mstudio.irecorder

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import org.json.JSONObject

/**
 * Holds a scheduled call that dials by itself until the moment is right. Runs only from the due time until
 * the call is placed (or cancelled); it is not running while idle.
 *
 * Every call it places comes after a countdown notification (Call now / Cancel): 5 seconds when the phone
 * is unlocked, 10 seconds when it is locked or the screen is off.
 *
 * - **Another call is going on** at the due time: waits until it ends, then the countdown and the call.
 * - **Pocket check** (setting, on by default): if the proximity sensor is covered at the due time, waits
 *   until the screen turns on and the sensor is uncovered, then the countdown.
 * - Otherwise the countdown starts at the due time. After 60 minutes of waiting it becomes the usual reminder.
 */
class PocketWaitService : Service(), SensorEventListener {
    private val main = Handler(Looper.getMainLooper())
    private val executor = java.util.concurrent.Executor { main.post(it) }
    private var sensors: SensorManager? = null
    private var proximity: Sensor? = null
    private var tel: TelephonyManager? = null
    private var phoneListening = false

    /** Last proximity reading; null until the first one arrives. Always false when the pocket check is off. */
    private var covered: Boolean? = null
    private var pocket = true
    private var id = 0L
    private var name = ""
    private var countdown = 0
    private var countFrom = 0
    private var fromDue = false
    private var registered = false

    /** True once the due time passed while another call was going on (or the phone was in a pocket). */
    private var waited = false

    private val phoneState = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
        override fun onCallStateChanged(state: Int) {
            evaluate("phone line")
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        AppLog.init(this)
        when (intent?.action) {
            ACTION_CALL_NOW -> dial("call now")
            ACTION_CANCEL -> finishWaiting(markDone = true, reason = "cancelled")
            else -> {
                val newId = intent?.getLongExtra(EXTRA_ID, 0L) ?: 0L
                if (newId == 0L) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                // A newer due call replaces one that is still waiting; the older becomes a reminder.
                if (id != 0L && id != newId) ScheduledCalls.get(this, id)?.let { ScheduledCalls.postReminder(this, it) }
                begin(newId)
            }
        }
        return START_NOT_STICKY
    }

    private fun begin(newId: Long) {
        cleanup()
        id = newId
        val o: JSONObject? = ScheduledCalls.get(this, id)
        if (o == null) {
            stopSelf()
            return
        }
        name = o.optString("name").ifBlank { o.optString("number") }
        countdown = 0
        waited = false
        pocket = Prefs.pocketWait(this)
        ScheduledCalls.createChannels(this)
        goForeground(waitingNotification())
        main.postDelayed(giveUp, MAX_WAIT_MS)
        registerReceiver(screen, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_USER_PRESENT)
        }, RECEIVER_NOT_EXPORTED)
        tel = getSystemService(TelephonyManager::class.java)
        try {
            tel?.registerTelephonyCallback(executor, phoneState)
            phoneListening = true
        } catch (_: SecurityException) {
        }
        sensors = getSystemService(SensorManager::class.java)
        proximity = if (pocket) sensors?.getDefaultSensor(Sensor.TYPE_PROXIMITY, true) ?: sensors?.getDefaultSensor(Sensor.TYPE_PROXIMITY) else null
        if (proximity == null) {
            covered = false
            evaluate("due")
            return
        }
        covered = null
        registered = sensors!!.registerListener(this, proximity, SensorManager.SENSOR_DELAY_NORMAL)
        // No reading within 2 s: treat as uncovered.
        main.postDelayed({
            if (covered == null) {
                covered = false
                evaluate("due")
            }
        }, 2000)
    }

    override fun onSensorChanged(e: SensorEvent) {
        val p = proximity ?: return
        val near = e.values[0] < p.maximumRange
        val first = covered == null
        covered = near
        evaluate(if (first) "due" else if (near) "covered" else "uncovered")
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) = evaluate(i.action ?: "screen")
    }

    private fun screenOn() = getSystemService(PowerManager::class.java).isInteractive

    private fun locked() = !screenOn() || getSystemService(android.app.KeyguardManager::class.java).isKeyguardLocked

    /** The countdown may go on: a due-time countdown only needs the phone out of a pocket. */
    private fun okToCount(): Boolean = if (fromDue) covered != true else phoneReady()

    /** Another call (ringing, dialing, active or on hold) is going on. */
    private fun busy(): Boolean = try {
        @Suppress("DEPRECATION")
        tel?.callState != TelephonyManager.CALL_STATE_IDLE
    } catch (_: SecurityException) {
        false
    }

    /** True when the phone is ready for the call (taken out, if the pocket check is on). */
    private fun phoneReady(): Boolean = !pocket || (covered == false && screenOn())

    /** Decides between waiting, counting down and dialing. */
    private fun evaluate(why: String) {
        if (id == 0L) return
        val c = covered ?: return
        AppLog.i(TAG, "$why: busy=${busy()} covered=$c screenOn=${screenOn()} countdown=$countdown waited=$waited")
        when {
            busy() -> {
                waited = true
                stopCountdown()
                notifyWaiting(busyNotification())
            }
            // Due time, nothing in the way: the countdown, then the call.
            why == "due" && !waited && !c -> if (countdown == 0) startCountdown(true)
            countdown > 0 && fromDue && !c -> {}
            phoneReady() -> if (countdown == 0) startCountdown(false)
            else -> {
                waited = true
                stopCountdown()
            }
        }
    }

    private fun startCountdown(due: Boolean) {
        fromDue = due
        countFrom = if (locked()) SECONDS_LOCKED else SECONDS_UNLOCKED
        countdown = countFrom
        AppLog.i(TAG, "countdown ${countFrom}s (locked=${locked()}, due=$due)")
        CountdownRing.start(this)
        tick.run()
    }

    private fun stopCountdown() {
        CountdownRing.stop()
        if (countdown == 0) {
            if (!busy()) notifyWaiting(waitingNotification())
            return
        }
        countdown = 0
        main.removeCallbacks(tick)
        notifyWaiting(if (busy()) busyNotification() else waitingNotification())
    }

    private val tick = object : Runnable {
        override fun run() {
            if (countdown <= 0) return
            if (busy() || !okToCount()) {
                stopCountdown()
                return
            }
            notifyWaiting(countdownNotification(countdown))
            countdown--
            if (countdown == 0) main.postDelayed({ if (!busy() && okToCount()) dial("countdown") else evaluate("recheck") }, 1000)
            else main.postDelayed(this, 1000)
        }
    }

    private val giveUp = Runnable {
        AppLog.i(TAG, "waited too long: reminder instead")
        ScheduledCalls.get(this, id)?.let { ScheduledCalls.postReminder(this, it) }
        finishWaiting(markDone = false, reason = "timeout")
    }

    private fun dial(reason: String) {
        CountdownRing.stop()
        val o = ScheduledCalls.get(this, id)
        AppLog.i(TAG, "dialing ($reason)")
        if (o != null) {
            // Waited for another call to end? If it was with this same person, the call is not needed.
            val talked = if (reason == "countdown") ScheduledCalls.talkedRecently(this, o.optString("number")) else null
            if (talked != null) {
                ScheduledCalls.skipBecauseTalked(this, o, talked)
                finishWaiting(markDone = false, reason = "skipped, talked recently")
                return
            }
            ScheduledCalls.setDone(this, id, true)
            ScheduledCalls.placeCall(this, o.optString("number"), o.optString("simId"), o.optBoolean("speaker"))
        }
        finishWaiting(markDone = false, reason = "dialed")
    }

    private fun finishWaiting(markDone: Boolean, reason: String) {
        AppLog.i(TAG, "stop waiting: $reason")
        if (markDone && id != 0L) ScheduledCalls.setDone(this, id, true)
        cleanup()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun cleanup() {
        CountdownRing.stop()
        main.removeCallbacksAndMessages(null)
        if (registered) sensors?.unregisterListener(this)
        registered = false
        if (phoneListening) {
            try {
                tel?.unregisterTelephonyCallback(phoneState)
            } catch (_: Exception) {
            }
            phoneListening = false
        }
        try {
            unregisterReceiver(screen)
        } catch (_: Exception) {
        }
        id = 0L
        countdown = 0
    }

    override fun onDestroy() {
        cleanup()
        super.onDestroy()
    }

    // ------------------------------------------------------------------ notification

    private fun goForeground(n: Notification) {
        startForeground(NOTIF, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
    }

    private fun notifyWaiting(n: Notification) = getSystemService(NotificationManager::class.java).notify(NOTIF, n)

    private fun pi(action: String, code: Int) = PendingIntent.getService(
        this, code, Intent(this, PocketWaitService::class.java).setAction(action),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun base(title: String, text: String) = Notification.Builder(this, ScheduledCalls.CH)
        .setSmallIcon(R.drawable.ic_rec)
        .setContentTitle(title)
        .setContentText(text)
        .setStyle(Notification.BigTextStyle().bigText(text))
        .setCategory(Notification.CATEGORY_REMINDER)
        .setOngoing(true)
        .setOnlyAlertOnce(true)
        .addAction(Notification.Action.Builder(null, "Call now", pi(ACTION_CALL_NOW, 1)).build())
        .addAction(Notification.Action.Builder(null, "Cancel", pi(ACTION_CANCEL, 2)).build())

    private fun waitingNotification() = base(
        "Call to $name is waiting",
        "Your phone seems to be in a pocket. iRecorder calls a few seconds after you take it out.",
    ).build()

    private fun busyNotification() = base(
        "Call to $name is waiting",
        "You are on another call. iRecorder calls a few seconds after it ends.",
    ).build()

    // Countdown alerts once (sound / heads-up), the seconds after it update quietly.
    private fun countdownNotification(s: Int) = base("Calling $name in $s…", "Scheduled call. Tap Cancel to stop, or Call now.")
        .setOnlyAlertOnce(s != countFrom)
        .setVisibility(Notification.VISIBILITY_PUBLIC)
        .setCategory(Notification.CATEGORY_CALL)
        .build()

    companion object {
        private const val TAG = "Pocket"
        private const val NOTIF = 1480
        private const val SECONDS_UNLOCKED = 5
        private const val SECONDS_LOCKED = 10
        private const val MAX_WAIT_MS = 60 * 60 * 1000L
        const val EXTRA_ID = "id"
        const val ACTION_CALL_NOW = "com.mstudio.irecorder.WAIT_CALL_NOW"
        const val ACTION_CANCEL = "com.mstudio.irecorder.WAIT_CANCEL"

        fun start(context: Context, id: Long, @Suppress("UNUSED_PARAMETER") item: JSONObject) {
            context.startForegroundService(Intent(context, PocketWaitService::class.java).putExtra(EXTRA_ID, id))
        }
    }
}

/**
 * Rings the phone during a scheduled call's countdown, following the phone's mode:
 * normal = the ringtone (ring volume), vibrate = vibration only, silent / Do Not Disturb = nothing.
 */
object CountdownRing {
    private var tone: android.media.Ringtone? = null
    private var vibrator: android.os.Vibrator? = null

    fun start(c: Context) {
        stop()
        val am = c.getSystemService(android.media.AudioManager::class.java)
        val mode = am.ringerMode
        val nm = c.getSystemService(NotificationManager::class.java)
        val dnd = nm.currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL
        AppLog.i("Pocket", "countdown ring: mode=$mode dnd=$dnd")
        if (dnd || mode == android.media.AudioManager.RINGER_MODE_SILENT) return
        if (mode == android.media.AudioManager.RINGER_MODE_NORMAL) {
            try {
                val uri = android.media.RingtoneManager.getActualDefaultRingtoneUri(c, android.media.RingtoneManager.TYPE_RINGTONE)
                    ?: android.provider.Settings.System.DEFAULT_RINGTONE_URI
                tone = android.media.RingtoneManager.getRingtone(c, uri)?.apply {
                    audioAttributes = android.media.AudioAttributes.Builder()
                        .setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    isLooping = true
                    play()
                }
            } catch (e: Exception) {
                AppLog.i("Pocket", "countdown ringtone failed: ${e.message}")
            }
        }
        // Vibrate mode: vibration only.
        if (mode == android.media.AudioManager.RINGER_MODE_VIBRATE) {
            val v = c.getSystemService(android.os.VibratorManager::class.java).defaultVibrator
            vibrator = v
            v.vibrate(android.os.VibrationEffect.createWaveform(longArrayOf(0, 800, 600), 0))
        }
    }

    fun stop() {
        try {
            tone?.stop()
        } catch (_: Exception) {
        }
        tone = null
        try {
            vibrator?.cancel()
        } catch (_: Exception) {
        }
        vibrator = null
    }
}
