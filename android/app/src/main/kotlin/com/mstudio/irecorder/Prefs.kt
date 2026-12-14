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

    /** SIM (phone line) calls: record them, and which directions. */
    fun simRecord(c: Context) = sp(c).getBoolean("sim_record", true)
    fun simIn(c: Context) = sp(c).getBoolean("sim_in", true)
    fun simOut(c: Context) = sp(c).getBoolean("sim_out", true)

    /** Boolean switches the UI may change by name (whitelist, so the channel cannot write arbitrary keys). */
    val switches = mapOf(
        "simRecord" to "sim_record", "simIn" to "sim_in", "simOut" to "sim_out",
        "pocketWait" to "pocket_wait", "redialOn" to "redial_on", "skipRecent" to "skip_recent",
    )

    /** Skip a scheduled call to someone you talked to in the last 20 minutes (or are talking to now). */
    fun skipRecent(c: Context) = sp(c).getBoolean("skip_recent", true)

    /** Scheduled calls: wait while the phone is in a pocket, and auto-redial of an unanswered scheduled call. */
    fun pocketWait(c: Context) = sp(c).getBoolean("pocket_wait", true)
    fun redialOn(c: Context) = sp(c).getBoolean("redial_on", true)
    fun redialTries(c: Context) = sp(c).getInt("redial_tries", 3).coerceIn(1, 10)
    fun redialGapSec(c: Context) = sp(c).getInt("redial_gap", 10).coerceIn(5, 60)

    /** Whitelisted number settings the UI may change by name. */
    val ints = mapOf("redialTries" to "redial_tries", "redialGap" to "redial_gap")

    fun getInt(c: Context, name: String): Int = when (name) {
        "redialTries" -> redialTries(c)
        "redialGap" -> redialGapSec(c)
        else -> 0
    }

    fun setInt(c: Context, name: String, v: Int) {
        val key = ints[name] ?: return
        sp(c).edit().putInt(key, v).apply()
    }

    /** Raw string storage for the scheduled calls list (JSON array). */
    fun scheduledJson(c: Context): String = sp(c).getString("scheduled_calls", "[]") ?: "[]"
    fun setScheduledJson(c: Context, v: String) = sp(c).edit().putString("scheduled_calls", v).apply()

    fun getSwitch(c: Context, name: String): Boolean = sp(c).getBoolean(switches[name] ?: name, true)

    fun setSwitch(c: Context, name: String, v: Boolean) {
        val key = switches[name] ?: return
        sp(c).edit().putBoolean(key, v).apply()
    }
}
