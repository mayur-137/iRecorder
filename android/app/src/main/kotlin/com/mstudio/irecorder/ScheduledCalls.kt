package com.mstudio.irecorder

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject

/**
 * Scheduled calls. The list lives here (not in Flutter) so alarms, notification buttons and the restart
 * after a reboot work while the app is closed. Google Phone stays the dialer: a call is placed with
 * [TelecomManager.placeCall] and the system hands it to the default dialer.
 *
 * An item: id, number, name, note, at (ms), auto (dials by itself / only a reminder), simId, done, speaker,
 * repeat ("" once, "day", "week", "month", "every"), days ("1,3,5", Monday = 1), monthDay, every (N days).
 */
object ScheduledCalls {
    const val CH = "scheduled_calls"
    const val CH_REDIAL = "auto_redial"
    const val CH_SKIP = "skipped_calls"
    /** A scheduled call is skipped when the same person was talked to within this time. */
    const val RECENT_MS = 20 * 60_000L
    private const val TAG = "Scheduler"

    fun createChannels(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannels(
            listOf(
                NotificationChannel(CH, "Scheduled calls", NotificationManager.IMPORTANCE_HIGH),
                NotificationChannel(CH_REDIAL, "Auto-redial", NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(null, null)
                    enableVibration(false)
                },
                NotificationChannel(CH_SKIP, "Skipped calls", NotificationManager.IMPORTANCE_LOW),
            )
        )
    }

    // ------------------------------------------------------------------ storage

    @Synchronized
    fun list(context: Context): List<JSONObject> = try {
        val a = JSONArray(Prefs.scheduledJson(context))
        (0 until a.length()).map { a.getJSONObject(it) }.sortedBy { it.optLong("at") }
    } catch (e: Exception) {
        emptyList()
    }

    @Synchronized
    private fun save(context: Context, items: List<JSONObject>) {
        val a = JSONArray()
        items.forEach { a.put(it) }
        Prefs.setScheduledJson(context, a.toString())
    }

    fun asMaps(context: Context): List<Map<String, Any?>> = list(context).map { o ->
        mapOf(
            "id" to o.optLong("id"),
            "number" to o.optString("number"),
            "name" to o.optString("name"),
            "note" to o.optString("note"),
            "at" to o.optLong("at"),
            "auto" to o.optBoolean("auto"),
            "simId" to o.optString("simId"),
            "done" to o.optBoolean("done"),
            "speaker" to o.optBoolean("speaker"),
            "repeat" to o.optString("repeat"),
            "days" to o.optString("days"),
            "monthDay" to o.optInt("monthDay"),
            "every" to o.optInt("every"),
        )
    }

    /** Adds a new item (id 0 or missing) or replaces the one with the same id. Returns its id. */
    fun put(context: Context, m: Map<*, *>): Long {
        val items = list(context).toMutableList()
        var id = (m["id"] as? Number)?.toLong() ?: 0L
        if (id == 0L) id = System.currentTimeMillis()
        val o = JSONObject()
            .put("id", id)
            .put("number", m["number"] as? String ?: "")
            .put("name", m["name"] as? String ?: "")
            .put("note", m["note"] as? String ?: "")
            .put("at", (m["at"] as? Number)?.toLong() ?: 0L)
            .put("auto", m["auto"] as? Boolean ?: false)
            .put("simId", m["simId"] as? String ?: "")
            .put("done", m["done"] as? Boolean ?: false)
            .put("speaker", m["speaker"] as? Boolean ?: false)
            .put("repeat", m["repeat"] as? String ?: "")
            .put("days", m["days"] as? String ?: "")
            .put("monthDay", (m["monthDay"] as? Number)?.toInt() ?: 0)
            .put("every", (m["every"] as? Number)?.toInt() ?: 0)
        if (isRepeating(o)) {
            // A repeating call is never done, and its time is always the next real occurrence
            // (the start date may not match the rule, e.g. "Mon, Wed" starting on a Sunday).
            o.put("done", false)
            o.put("at", nextAt(o, maxOf(System.currentTimeMillis(), o.optLong("at") - 1)))
        }
        items.removeAll { it.optLong("id") == id }
        items.add(o)
        save(context, items)
        arm(context, o)
        return id
    }

    fun delete(context: Context, id: Long) {
        save(context, list(context).filter { it.optLong("id") != id })
        cancelAlarm(context, id)
        context.getSystemService(NotificationManager::class.java).cancel(notifId(id))
    }

    fun setDone(context: Context, id: Long, done: Boolean) {
        val items = list(context)
        val o = items.firstOrNull { it.optLong("id") == id } ?: return
        if (isRepeating(o)) {
            // The occurrence that fired was handled. The next one is already armed (onDue moved it),
            // so only the notification goes away.
            context.getSystemService(NotificationManager::class.java).cancel(notifId(id))
            return
        }
        o.put("done", done)
        save(context, items)
        if (done) {
            cancelAlarm(context, id)
            context.getSystemService(NotificationManager::class.java).cancel(notifId(id))
        } else arm(context, o)
    }

    fun snooze(context: Context, id: Long, minutes: Int) {
        val items = list(context)
        val o = items.firstOrNull { it.optLong("id") == id } ?: return
        if (isRepeating(o)) {
            // Keep the repeat as it is; the snoozed call is a separate one-time item.
            context.getSystemService(NotificationManager::class.java).cancel(notifId(id))
            val m = HashMap<String, Any?>()
            o.keys().forEach { k -> m[k] = o.get(k) }
            m["id"] = 0L
            m["repeat"] = ""
            m["at"] = System.currentTimeMillis() + minutes * 60_000L
            put(context, m)
            return
        }
        o.put("at", System.currentTimeMillis() + minutes * 60_000L).put("done", false)
        save(context, items)
        arm(context, o)
        context.getSystemService(NotificationManager::class.java).cancel(notifId(id))
    }

    fun get(context: Context, id: Long): JSONObject? = list(context).firstOrNull { it.optLong("id") == id }

    /** Sets the SIM ("" = the phone's default) of every scheduled call at once. Returns how many were changed. */
    fun setSimForAll(context: Context, simId: String): Int {
        val items = list(context)
        var n = 0
        items.forEach {
            if (it.optString("simId") != simId) {
                it.put("simId", simId)
                n++
            }
        }
        if (n > 0) save(context, items)
        AppLog.i(TAG, "SIM for all scheduled calls: ${simId.ifEmpty { "default" }} ($n changed)")
        return n
    }

    /** The user pressed "Call now": the occurrence is handled and the call goes out at once (no countdown). */
    fun callNow(context: Context, id: Long) {
        val o = get(context, id) ?: return
        if (isRepeating(o)) skipNext(context, id) else setDone(context, id, true)
        placeCall(context, o.optString("number"), o.optString("simId"), o.optBoolean("speaker"))
    }

    // ------------------------------------------------------------------ repeats

    fun isRepeating(o: JSONObject) = o.optString("repeat") in setOf("day", "week", "month", "every")

    /** Moves a repeating item to its next occurrence after now and arms it. Returns false for one-time items. */
    fun skipNext(context: Context, id: Long): Boolean {
        val items = list(context)
        val o = items.firstOrNull { it.optLong("id") == id } ?: return false
        if (!isRepeating(o)) return false
        o.put("at", nextAt(o, maxOf(System.currentTimeMillis(), o.optLong("at"))))
        save(context, items)
        arm(context, o)
        return true
    }

    /**
     * The first time of the rule strictly after [after]. The time of day comes from the item's "at";
     * "every N days" counts from "at". Day 31 in a shorter month means its last day.
     */
    fun nextAt(o: JSONObject, after: Long): Long {
        val zone = java.time.ZoneId.systemDefault()
        val base = java.time.Instant.ofEpochMilli(o.optLong("at")).atZone(zone)
        val time = base.toLocalTime().withSecond(0).withNano(0)
        val from = java.time.Instant.ofEpochMilli(after).atZone(zone).toLocalDate()
        fun ms(d: java.time.LocalDate) = d.atTime(time).atZone(zone).toInstant().toEpochMilli()
        when (o.optString("repeat")) {
            "every" -> {
                val step = o.optInt("every").coerceIn(1, 365).toLong()
                var d = base.toLocalDate()
                if (ms(d) <= after) {
                    val gap = java.time.temporal.ChronoUnit.DAYS.between(d, from).coerceAtLeast(0)
                    d = d.plusDays(gap / step * step)
                    while (ms(d) <= after) d = d.plusDays(step)
                }
                return ms(d)
            }
            "month" -> {
                val want = o.optInt("monthDay").takeIf { it in 1..31 } ?: base.dayOfMonth
                var ym = java.time.YearMonth.from(from).minusMonths(1)
                repeat(14) {
                    val d = ym.atDay(minOf(want, ym.lengthOfMonth()))
                    if (ms(d) > after) return ms(d)
                    ym = ym.plusMonths(1)
                }
            }
            else -> {
                val days = o.optString("days").split(',').mapNotNull { it.trim().toIntOrNull() }.filter { it in 1..7 }.toSet()
                    .ifEmpty { setOf(base.dayOfWeek.value) }
                for (i in -1..8) {
                    val d = from.plusDays(i.toLong())
                    if (o.optString("repeat") == "week" && d.dayOfWeek.value !in days) continue
                    if (ms(d) > after) return ms(d)
                }
            }
        }
        return after + 86_400_000L
    }

    // ------------------------------------------------------------------ import

    /**
     * Imports the scheduled calls of an iCaller backup file (JSON, key "scheduled"). Finished one-time calls
     * are skipped, a call that is already here (same number, time and rule) is skipped, and every repeating
     * call gets its next real time. "Mic muted" does not exist here and is dropped. Returns how many were added.
     */
    fun importBackup(context: Context, text: String): Int {
        val root = JSONObject(text)
        val src = root.optJSONArray("scheduled") ?: return 0
        val existing = list(context)
        var added = 0
        for (i in 0 until src.length()) {
            val o = src.getJSONObject(i)
            if (!isRepeating(o) && o.optBoolean("done")) continue
            val dup = existing.any {
                it.optString("number") == o.optString("number") && it.optString("repeat") == o.optString("repeat") &&
                    (isRepeating(it) || it.optLong("at") == o.optLong("at"))
            }
            if (dup) continue
            val m = HashMap<String, Any?>()
            o.keys().forEach { k -> m[k] = o.get(k) }
            // A new id when this one is taken, so nothing is overwritten.
            val id = o.optLong("id")
            m["id"] = if (get(context, id) != null || id == 0L) System.currentTimeMillis() + i else id
            put(context, m)
            added++
        }
        AppLog.i(TAG, "imported $added of ${src.length()} scheduled calls")
        return added
    }

    // ------------------------------------------------------------------ alarms

    /** After a reboot or app update all alarms are gone; set them again. */
    fun armAll(context: Context) {
        list(context).forEach { arm(context, it) }
    }

    private fun arm(context: Context, o: JSONObject) {
        val id = o.optLong("id")
        cancelAlarm(context, id)
        if (o.optBoolean("done")) return
        // Missed while the phone was off: fire shortly so the user still sees it.
        val at = maxOf(o.optLong("at"), System.currentTimeMillis() + 2000)
        Alarms.setExact(context, at, duePi(context, id))
        AppLog.i(TAG, "armed id=$id at=$at")
    }

    private fun cancelAlarm(context: Context, id: Long) {
        context.getSystemService(AlarmManager::class.java).cancel(duePi(context, id))
    }

    private fun duePi(context: Context, id: Long) = PendingIntent.getBroadcast(
        context, (id % Int.MAX_VALUE).toInt(),
        Intent(context, ScheduledReceiver::class.java).setAction(ScheduledReceiver.ACTION_DUE).putExtra(ScheduledReceiver.EXTRA_ID, id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    // ------------------------------------------------------------------ when it is time

    fun notifId(id: Long) = 1500 + ((id % 100000).toInt() and 0x3FFF)

    fun onDue(context: Context, id: Long) {
        val o = get(context, id) ?: return
        if (o.optBoolean("done")) return
        AppLog.i(TAG, "due id=$id auto=${o.optBoolean("auto")} repeat=${o.optString("repeat")}")
        // A repeating call is moved to its next time right away; this time goes on as usual below.
        if (isRepeating(o)) skipNext(context, id)
        // Just talked to this person (or still on the call with them)? Then this call is not needed.
        talkedRecently(context, o.optString("number"))?.let { talkedAt ->
            skipBecauseTalked(context, o, talkedAt)
            return
        }
        if (o.optBoolean("auto")) {
            // On another call, or the phone in a pocket? PocketWaitService waits, counts down, then calls.
            try {
                PocketWaitService.start(context, id, o)
                return
            } catch (e: Exception) {
                AppLog.i(TAG, "wait service could not start: $e")
            }
            setDone(context, id, true)
            placeCall(context, o.optString("number"), o.optString("simId"), o.optBoolean("speaker"))
            return
        }
        postReminder(context, o)
    }

    private fun digits(n: String) = n.filter { it.isDigit() }.takeLast(10)

    /**
     * When the newest answered call with [number] ended, if that was within the last 20 minutes (a call that is
     * still going on is not in the call log yet, so it is seen again once it ends). null = not talked recently,
     * or the setting is off. Needs READ_CALL_LOG.
     */
    fun talkedRecently(context: Context, number: String): Long? {
        if (!Prefs.skipRecent(context) || number.isBlank()) return null
        val now = System.currentTimeMillis()
        return try {
            context.contentResolver.query(
                android.provider.CallLog.Calls.CONTENT_URI,
                arrayOf(
                    android.provider.CallLog.Calls.NUMBER, android.provider.CallLog.Calls.DURATION,
                    android.provider.CallLog.Calls.DATE,
                ),
                "${android.provider.CallLog.Calls.DATE} >= ?", arrayOf((now - 6 * 3_600_000L).toString()),
                "${android.provider.CallLog.Calls.DATE} DESC"
            )?.use { c ->
                var found: Long? = null
                while (c.moveToNext()) {
                    if (c.getLong(1) <= 0) continue // not answered
                    if (digits(c.getString(0) ?: "") != digits(number)) continue
                    val end = c.getLong(2) + c.getLong(1) * 1000
                    if (now - end <= RECENT_MS) found = end
                    break // the newest answered call with this person decides
                }
                found
            }
        } catch (_: SecurityException) {
            null
        }
    }

    /** This occurrence is dropped: a one-time call is finished, a repeating one keeps its next time. */
    fun skipBecauseTalked(context: Context, o: JSONObject, talkedAt: Long) {
        val id = o.optLong("id")
        AppLog.i(TAG, "skipped id=$id: talked at $talkedAt (within 20 min)")
        if (!isRepeating(o)) setDone(context, id, true)
        createChannels(context)
        val name = o.optString("name").ifBlank { o.optString("number") }
        val time = java.text.SimpleDateFormat("h:mm a", java.util.Locale.ENGLISH).format(java.util.Date(talkedAt))
        context.getSystemService(NotificationManager::class.java).notify(
            notifId(id),
            Notification.Builder(context, CH_SKIP)
                .setSmallIcon(R.drawable.ic_rec)
                .setContentTitle("Skipped call to $name")
                .setContentText("You talked to them at $time")
                .setAutoCancel(true)
                .build()
        )
    }

    /** The "Time to call" notification with Call / In 10 min / Done. */
    fun postReminder(context: Context, o: JSONObject) {
        createChannels(context)
        val id = o.optLong("id")
        val number = o.optString("number")
        val name = o.optString("name").ifBlank { number }
        val note = o.optString("note")
        val b = Notification.Builder(context, CH)
            .setSmallIcon(R.drawable.ic_rec)
            .setContentTitle("Time to call $name")
            .setContentText(note.ifBlank { number })
            .setCategory(Notification.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(action(context, ScheduledReceiver.ACTION_CALL, id, 0))
            .addAction(Notification.Action.Builder(null, "Call", action(context, ScheduledReceiver.ACTION_CALL, id, 1)).build())
            .addAction(Notification.Action.Builder(null, "In 10 min", action(context, ScheduledReceiver.ACTION_SNOOZE, id, 2)).build())
            .addAction(Notification.Action.Builder(null, "Done", action(context, ScheduledReceiver.ACTION_DONE, id, 3)).build())
        if (note.isNotBlank()) b.setStyle(Notification.BigTextStyle().bigText(note))
        context.getSystemService(NotificationManager::class.java).notify(notifId(id), b.build())
    }

    private fun action(context: Context, act: String, id: Long, slot: Int) = PendingIntent.getBroadcast(
        context, notifId(id) * 8 + slot,
        Intent(context, ScheduledReceiver::class.java).setAction(act).putExtra(ScheduledReceiver.EXTRA_ID, id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    /** The phone accounts (SIMs) that can place calls: [{id, label}]. A SIM whose name cannot be read shows its id. */
    fun sims(context: Context): List<Map<String, String>> {
        val tm = context.getSystemService(TelecomManager::class.java)
        val handles = try {
            tm.callCapablePhoneAccounts
        } catch (e: SecurityException) {
            AppLog.i(TAG, "SIM list not allowed: $e")
            return emptyList()
        }
        return handles.map { h ->
            val label = try {
                tm.getPhoneAccount(h)?.label?.toString()
            } catch (e: SecurityException) {
                null
            }
            mapOf("id" to h.id, "label" to (label?.takeIf { it.isNotBlank() } ?: "SIM ${h.id}"))
        }
    }

    /**
     * Places the call through the system (Google Phone handles it). [speaker] asks the dialer to start on
     * the speaker. A call from the scheduler is also watched, so an unanswered one can be redialled.
     */
    fun placeCall(context: Context, number: String, simId: String?, speaker: Boolean = false, handle: PhoneAccountHandle? = null, redial: Boolean = true) {
        if (number.isBlank()) return
        val ctx = context.applicationContext
        try {
            val tm = ctx.getSystemService(TelecomManager::class.java)
            val extras = Bundle()
            val h = handle ?: if (simId.isNullOrEmpty()) null else tm.callCapablePhoneAccounts.firstOrNull { it.id == simId }
            h?.let { extras.putParcelable(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, it) }
            if (speaker) extras.putBoolean(TelecomManager.EXTRA_START_CALL_WITH_SPEAKERPHONE, true)
            AppLog.i(TAG, "placing call (speaker=$speaker, sim=${h?.id ?: "default"})")
            tm.placeCall(Uri.fromParts("tel", number, null), extras)
            if (redial) Redial.watch(ctx, number, h, speaker)
        } catch (e: SecurityException) {
            AppLog.i(TAG, "could not call: phone permission missing")
            Handler(Looper.getMainLooper()).post {
                Toast.makeText(ctx, "Could not call. Allow the Phone permission in iRecorder.", Toast.LENGTH_LONG).show()
            }
        }
    }
}

class ScheduledReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        AppLog.init(app)
        val id = intent.getLongExtra(EXTRA_ID, 0L)
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> ScheduledCalls.armAll(app)
            ACTION_DUE -> ScheduledCalls.onDue(app, id)
            ACTION_CALL -> ScheduledCalls.callNow(app, id)
            ACTION_SNOOZE -> ScheduledCalls.snooze(app, id, 10)
            ACTION_DONE -> ScheduledCalls.setDone(app, id, true)
            ACTION_REDIAL -> Redial.fire(app)
            ACTION_REDIAL_CANCEL -> Redial.cancel(app)
        }
    }

    companion object {
        const val ACTION_DUE = "com.mstudio.irecorder.SCHED_DUE"
        const val ACTION_CALL = "com.mstudio.irecorder.SCHED_CALL"
        const val ACTION_SNOOZE = "com.mstudio.irecorder.SCHED_SNOOZE"
        const val ACTION_DONE = "com.mstudio.irecorder.SCHED_DONE"
        const val ACTION_REDIAL = "com.mstudio.irecorder.REDIAL"
        const val ACTION_REDIAL_CANCEL = "com.mstudio.irecorder.REDIAL_CANCEL"
        const val EXTRA_ID = "id"
    }
}
