package com.mstudio.irecorder

import android.content.Context
import android.os.Handler
import android.os.Looper
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors

/** Which app the current call belongs to, learned from the call notification. */
object CallContext {
    @Volatile var notifPkg: String? = null

    /** The call app if we can tell, else null. */
    fun currentApp(): String? = notifPkg ?: CallNotificationListener.knownActivePkg()

    /** Pseudo package for a phone-line call. */
    const val SIM = "sim"

    fun label(pkg: String?) = when (pkg) {
        null -> "unknown app"
        SIM -> "SIM call"
        else -> KnownApps.names[pkg] ?: pkg
    }
}

/** One recording at a time: idle / starting / recording. Start and stop run off the main thread. */
object Session {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val listeners = CopyOnWriteArrayList<() -> Unit>()

    @Volatile var recording = false
        private set
    @Volatile var starting = false
        private set

    /** True when the user started it by hand (tile / button): the monitor never stops it. */
    @Volatile var manual = false
        private set
    @Volatile var app: String? = null
        private set
    @Volatile var startedAt = 0L
        private set
    @Volatile var lastError: String? = null
        private set

    /** The call ended while the recorder was still starting: stop as soon as it is up. */
    @Volatile private var stopWhenUp = false

    fun addListener(l: () -> Unit) { listeners.add(l) }
    fun removeListener(l: () -> Unit) { listeners.remove(l) }
    private fun changed() = main.post { listeners.forEach { it() } }

    fun busy() = recording || starting

    fun start(c: Context, reason: String, byUser: Boolean, appPkg: String?) {
        if (busy()) return
        val ctx = c.applicationContext
        starting = true
        stopWhenUp = false
        manual = byUser
        app = appPkg
        lastError = null
        changed()
        AppLog.i("Session", "start ($reason) app=${CallContext.label(appPkg)}")
        io.execute {
            // Android gives the microphone to Nothing Recorder only when the app that presses its record
            // card is visible (a widget press comes from the launcher). A background press gets
            // "Foreground service started from background can not have ... microphone access". So keep a
            // small dot (a visible window of ours) on screen while pressing and recording.
            val dot = OverlayDot.show(ctx)
            if (dot) try { Thread.sleep(400) } catch (_: InterruptedException) {}
            val ok = try {
                NothingRec.start(ctx)
            } catch (e: Exception) {
                AppLog.i("Session", "start error: $e"); false
            }
            if (ok) {
                startedAt = System.currentTimeMillis()
                val silenced = NothingRec.micSilenced(ctx)
                AppLog.i("Session", "Nothing mic ${if (silenced) "SILENCED" else "ok (your voice is recorded)"}")
                if (silenced) {
                    lastError = if (dot) "Your voice may be missing (see Logs)"
                    else "Allow \"Display over other apps\" so your own voice is recorded too"
                }
            } else {
                OverlayDot.hide()
                lastError = "Nothing Recorder did not start (see Logs)"
            }
            recording = ok
            starting = false
            AppLog.i("Session", if (ok) "recording" else "FAILED to start")
            changed()
            if (ok && stopWhenUp) stop(ctx, "call ended while starting")
            // The call may have ended while the recorder was starting: let the monitor decide again.
            else if (ok && !byUser) CallMonitor.nudge()
        }
    }

    fun stop(c: Context, reason: String) {
        if (starting) {
            stopWhenUp = true
            return
        }
        if (!recording) return
        val ctx = c.applicationContext
        recording = false
        manual = false
        OverlayDot.hide()
        AppLog.i("Session", "stop ($reason), ran ${(System.currentTimeMillis() - startedAt) / 1000}s")
        io.execute { NothingRec.stop(ctx) }
        changed()
    }
}

object Controls {
    /** Same action for the Quick Settings tile and the app button. */
    fun toggleManual(c: Context) {
        if (Session.recording) Session.stop(c, "manual stop")
        else Session.start(c, "manual", true, CallContext.currentApp())
    }
}
