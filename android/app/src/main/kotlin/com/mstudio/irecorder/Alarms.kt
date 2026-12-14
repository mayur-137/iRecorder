package com.mstudio.irecorder

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context

/** Alarm helper shared by the scheduler and redial. */
object Alarms {
    /** Exact alarm that also fires in Doze; an inexact one if exact alarms are not allowed. */
    fun setExact(context: Context, at: Long, pi: PendingIntent) {
        val am = context.getSystemService(AlarmManager::class.java)
        try {
            if (am.canScheduleExactAlarms()) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                return
            }
        } catch (_: SecurityException) {
            // Fall through to an inexact alarm.
        }
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
    }

    fun exactAllowed(context: Context): Boolean = try {
        context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
    } catch (_: Exception) {
        false
    }
}
