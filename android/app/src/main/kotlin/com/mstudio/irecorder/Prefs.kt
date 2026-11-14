package com.mstudio.irecorder

import android.content.Context

/** Apps iRecorder knows by name. Calls from any other app are still recorded when "other apps" is on. */
object KnownApps {
    val names = linkedMapOf(
        "com.whatsapp" to "WhatsApp",
        "com.whatsapp.w4b" to "WhatsApp Business",
        "com.google.android.apps.tachyon" to "Google Meet",
        "com.google.android.apps.meetings" to "Google Meet (meetings)",
        "us.zoom.videomeetings" to "Zoom",
        "com.instagram.android" to "Instagram",
    )
}

object Prefs {
    private fun sp(c: Context) = c.applicationContext.getSharedPreferences("irecorder", Context.MODE_PRIVATE)

    /** "Auto-record calls". On by default. */
    fun monitoring(c: Context) = sp(c).getBoolean("monitoring", true)
    fun setMonitoring(c: Context, v: Boolean) = sp(c).edit().putBoolean("monitoring", v).apply()

    fun appEnabled(c: Context, pkg: String) = sp(c).getBoolean("app_$pkg", true)
    fun setAppEnabled(c: Context, pkg: String, v: Boolean) = sp(c).edit().putBoolean("app_$pkg", v).apply()

    /** Record calls from apps that are not in [KnownApps]. */
    fun otherApps(c: Context) = sp(c).getBoolean("other_apps", true)
    fun setOtherApps(c: Context, v: Boolean) = sp(c).edit().putBoolean("other_apps", v).apply()
}
