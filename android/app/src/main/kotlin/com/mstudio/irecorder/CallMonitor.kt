package com.mstudio.irecorder

import android.content.Context
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.telephony.TelephonyManager

/**
 * Decides when an internet call (WhatsApp, Meet, Zoom, Instagram, ...) starts and ends.
 *
 * Event driven, no polling and no foreground service: it lives inside [CallNotificationListener], which
 * Android keeps bound by itself, and listens for audio-mode changes. Calling apps put Android's audio
 * into MODE_IN_COMMUNICATION while a call is on. A timer is only scheduled around a call (to ignore a
 * short blip when it starts, and to confirm that it really ended), never while idle.
 *
 * A SIM call is left to iCaller: while the phone line is busy this does nothing, so the two apps never
 * both start Nothing Recorder.
 */
object CallMonitor {
    private const val START_AFTER_MS = 1500L
    private const val STOP_AFTER_MS = 3000L
    private const val WATCHDOG_MS = 20_000L

    private val handler = Handler(Looper.getMainLooper())
    private val executor = java.util.concurrent.Executor { handler.post(it) }
    private val recheck = Runnable { evaluate() }

    private var ctx: Context? = null
    private var audio: AudioManager? = null
    private var tel: TelephonyManager? = null

    private var attached = false
    private var listening = false
    private var activeSince = 0L
    private var inactiveSince = 0L
    private var skipLogged = false

    private val modeListener = AudioManager.OnModeChangedListener { evaluate() }

    /** The notification listener is connected: monitoring can run. */
    fun attach(c: Context) {
        ctx = c.applicationContext
        audio = ctx!!.getSystemService(AudioManager::class.java)
        tel = ctx!!.getSystemService(TelephonyManager::class.java)
        attached = true
        apply()
    }

    fun detach() {
        attached = false
        apply()
    }

    /** True while the audio-mode listener is registered (monitoring on and the listener connected). */
    fun running() = listening

    /** Call after the "Auto-record calls" switch changes. */
    fun apply() {
        val c = ctx ?: return
        val want = attached && Prefs.monitoring(c)
        val a = audio ?: return
        if (want && !listening) {
            a.addOnModeChangedListener(executor, modeListener)
            listening = true
            AppLog.i("Monitor", "on")
            evaluate()
        } else if (!want && listening) {
            a.removeOnModeChangedListener(modeListener)
            handler.removeCallbacks(recheck)
            listening = false
            activeSince = 0
            inactiveSince = 0
            if (Session.recording && !Session.manual) Session.stop(c, "monitor turned off")
            AppLog.i("Monitor", "off")
        }
    }

    private fun simCallBusy(): Boolean = try {
        @Suppress("DEPRECATION")
        tel?.callState != TelephonyManager.CALL_STATE_IDLE
    } catch (_: SecurityException) {
        false // READ_PHONE_STATE not granted: cannot tell, treat as no SIM call
    }

    private fun allowed(c: Context, pkg: String?): Boolean = when {
        pkg == null -> Prefs.otherApps(c)
        KnownApps.names.containsKey(pkg) -> Prefs.appEnabled(c, pkg)
        else -> Prefs.otherApps(c)
    }

    private fun schedule(ms: Long) {
        handler.removeCallbacks(recheck)
        handler.postDelayed(recheck, ms.coerceAtLeast(50))
    }

    private fun evaluate() {
        val c = ctx ?: return
        val a = audio ?: return
        if (!listening) return
        val now = SystemClock.elapsedRealtime()
        val inCall = a.mode == AudioManager.MODE_IN_COMMUNICATION && !simCallBusy()

        if (inCall) {
            inactiveSince = 0
            if (activeSince == 0L) activeSince = now
            if (!Session.busy()) {
                val wait = START_AFTER_MS - (now - activeSince)
                if (wait > 0) {
                    schedule(wait)
                } else {
                    val pkg = CallContext.currentApp()
                    if (allowed(c, pkg)) {
                        skipLogged = false
                        Session.start(c, "call detected", false, pkg)
                    } else if (!skipLogged) {
                        skipLogged = true
                        AppLog.i("Monitor", "call from ${CallContext.label(pkg)} skipped (turned off)")
                    }
                }
            }
            // Safety net in case the "call ended" mode change is missed.
            if (Session.recording && !Session.manual) schedule(WATCHDOG_MS)
        } else {
            activeSince = 0
            skipLogged = false
            if (inactiveSince == 0L) inactiveSince = now
            if (Session.recording && !Session.manual) {
                val wait = STOP_AFTER_MS - (now - inactiveSince)
                if (wait > 0) schedule(wait) else Session.stop(c, "call ended")
            }
        }
    }
}
