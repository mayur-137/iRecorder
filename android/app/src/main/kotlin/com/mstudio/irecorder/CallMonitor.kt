package com.mstudio.irecorder

import android.content.Context
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager

/**
 * Decides when an internet call (WhatsApp, Meet, Zoom, Instagram, ...) starts and ends.
 *
 * Event driven, no polling and no foreground service: it lives inside [CallNotificationListener], which
 * Android keeps bound by itself, and listens for audio-mode changes. Calling apps put Android's audio
 * into MODE_IN_COMMUNICATION while a call is on. A timer is only scheduled around a call (to ignore a
 * short blip when it starts, and to confirm that it really ended), never while idle.
 *
 * SIM (phone line) calls are recorded too, with the same Nothing Recorder trigger: Google Phone stays the
 * dialer, so this only follows the phone state (TelephonyCallback, event driven). Android tells a non-dialer
 * app OFFHOOK when an outgoing call starts dialing, not when it is answered, so an outgoing SIM call is
 * recorded from dialing (ringing included). An incoming call is recorded from the moment it is answered.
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

    /** Phone line state: IDLE / RINGING / OFFHOOK, and whether the current OFFHOOK call came in ringing. */
    private var simState = TelephonyManager.CALL_STATE_IDLE
    private var simIncoming = false
    private var simListening = false

    private val simListener = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
        override fun onCallStateChanged(state: Int) {
            if (state == TelephonyManager.CALL_STATE_OFFHOOK) {
                simIncoming = simState == TelephonyManager.CALL_STATE_RINGING
            }
            if (state != simState) AppLog.i("Monitor", "phone line ${stateName(state)}${if (state == 2) if (simIncoming) " (incoming)" else " (outgoing)" else ""}")
            simState = state
            evaluate()
        }
    }

    private fun stateName(s: Int) = when (s) {
        TelephonyManager.CALL_STATE_RINGING -> "ringing"
        TelephonyManager.CALL_STATE_OFFHOOK -> "in call"
        else -> "idle"
    }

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

    /** Check the call state again soon (a recording just finished starting, the call may have ended meanwhile). */
    fun nudge() {
        handler.post { evaluate() }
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
            registerSim()
            listening = true
            AppLog.i("Monitor", "on")
            evaluate()
        } else if (!want && listening) {
            a.removeOnModeChangedListener(modeListener)
            unregisterSim()
            handler.removeCallbacks(recheck)
            listening = false
            activeSince = 0
            inactiveSince = 0
            if (Session.recording && !Session.manual) Session.stop(c, "monitor turned off")
            AppLog.i("Monitor", "off")
        }
    }

    /** Follows the phone line. Needs READ_PHONE_STATE; without it SIM calls are simply not seen. */
    fun registerSim() {
        val t = tel ?: return
        if (simListening) return
        try {
            @Suppress("DEPRECATION")
            simState = t.callState
            t.registerTelephonyCallback(executor, simListener)
            simListening = true
            AppLog.i("Monitor", "phone line watched")
        } catch (e: SecurityException) {
            AppLog.i("Monitor", "SIM calls not watched: phone permission missing")
        }
    }

    private fun unregisterSim() {
        if (!simListening) return
        try {
            tel?.unregisterTelephonyCallback(simListener)
        } catch (_: Exception) {
        }
        simListening = false
        simState = TelephonyManager.CALL_STATE_IDLE
    }

    /** Called when the phone permission is granted later. */
    fun permissionChanged() {
        if (listening) registerSim()
    }

    /** A SIM call is on and the settings ask to record it (direction decides which switch counts). */
    private fun simWanted(c: Context): Boolean =
        simState == TelephonyManager.CALL_STATE_OFFHOOK && Prefs.simRecord(c) &&
            (if (simIncoming) Prefs.simIn(c) else Prefs.simOut(c))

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
        val sim = simWanted(c)
        val inCall = sim || (a.mode == AudioManager.MODE_IN_COMMUNICATION && simState == TelephonyManager.CALL_STATE_IDLE)

        if (inCall) {
            inactiveSince = 0
            if (activeSince == 0L) activeSince = now
            if (!Session.busy()) {
                val wait = START_AFTER_MS - (now - activeSince)
                if (wait > 0) {
                    schedule(wait)
                } else {
                    val pkg = if (sim) CallContext.SIM else CallContext.currentApp()
                    if (sim || allowed(c, pkg)) {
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
            // Also while the recorder is still starting: Session.stop() then stops it as soon as it is up.
            if ((Session.recording || Session.starting) && !Session.manual) {
                val wait = STOP_AFTER_MS - (now - inactiveSince)
                if (wait > 0) schedule(wait) else Session.stop(c, "call ended")
            }
        }
    }
}
