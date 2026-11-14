package com.mstudio.irecorder

import android.animation.ObjectAnimator
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.animation.AccelerateDecelerateInterpolator

/**
 * A small blinking red dot in the status bar, at the right of the battery, while a call is recorded
 * (like Android's own camera / microphone indicator). Needs "Display over other apps".
 *
 * It is also what makes the recording work: Nothing Recorder's record card is pressed with a
 * PendingIntent, and Android lets the service it starts use the microphone only if the app that sent
 * the PendingIntent is visible (the launcher is, when the widget is tapped). Sent from the background
 * the logs say "Foreground service started from background can not have ... microphone access" and your
 * own voice is silenced. A visible window of this app is what makes the sender visible.
 */
object OverlayDot {
    private const val SIZE_DP = 9f

    /** Distance from the right screen edge, in dp: just right of the battery icon. */
    private const val RIGHT_MARGIN_DP = 12f

    private val main = Handler(Looper.getMainLooper())
    private var view: View? = null
    private var wm: WindowManager? = null
    private var blink: ObjectAnimator? = null
    private val previewEnd = Runnable { if (!Session.busy()) hide() }

    /** Shows the dot. Returns false when the permission is missing. Safe to call from any thread. */
    fun show(c: Context): Boolean {
        val ctx = c.applicationContext
        if (!Settings.canDrawOverlays(ctx)) {
            AppLog.i("Overlay", "no 'Display over other apps' permission")
            return false
        }
        main.post { add(ctx) }
        return true
    }

    /** Shows the dot for a few seconds, to check where it sits. */
    fun preview(c: Context): Boolean {
        val ok = show(c)
        main.removeCallbacks(previewEnd)
        if (ok) main.postDelayed(previewEnd, 6000)
        return ok
    }

    fun hide() {
        main.post {
            main.removeCallbacks(previewEnd)
            blink?.cancel()
            blink = null
            val v = view ?: return@post
            try {
                wm?.removeView(v)
            } catch (_: Exception) {
            }
            view = null
            AppLog.i("Overlay", "dot hidden")
        }
    }

    private fun statusBarHeight(c: Context): Int {
        val id = c.resources.getIdentifier("status_bar_height", "dimen", "android")
        return if (id > 0) c.resources.getDimensionPixelSize(id) else (24 * c.resources.displayMetrics.density).toInt()
    }

    private fun add(ctx: Context) {
        if (view != null) return
        try {
            val d = ctx.resources.displayMetrics.density
            val size = (SIZE_DP * d).toInt()
            val v = View(ctx).apply {
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(Color.rgb(255, 45, 45))
                }
            }
            val lp = WindowManager.LayoutParams(
                size, size,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.END
                x = (RIGHT_MARGIN_DP * d).toInt()
                y = ((statusBarHeight(ctx) - size) / 2).coerceAtLeast(0)
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                title = "iRecorder recording dot"
            }
            val w = ctx.getSystemService(WindowManager::class.java)
            w.addView(v, lp)
            view = v
            wm = w
            blink = ObjectAnimator.ofFloat(v, View.ALPHA, 1f, 0.15f).apply {
                duration = 650
                repeatMode = ObjectAnimator.REVERSE
                repeatCount = ObjectAnimator.INFINITE
                interpolator = AccelerateDecelerateInterpolator()
                start()
            }
            AppLog.i("Overlay", "dot shown")
        } catch (e: Exception) {
            AppLog.i("Overlay", "could not show dot: $e")
        }
    }
}
