package com.mstudio.irecorder

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * Home of the call monitor. Android keeps a notification listener bound by itself, so no foreground
 * service (and no "watching" notification) is needed. It also tells which app posted the call
 * notification (category "call"), so a recording can be labelled.
 */
class CallNotificationListener : NotificationListenerService() {
    override fun onListenerConnected() {
        AppLog.init(this)
        instance = this
        removeOldMonitorNotification(this)
        AppLog.i("Listener", "connected")
        try {
            activeNotifications?.forEach { onNotificationPosted(it) }
        } catch (_: Exception) {
        }
        CallMonitor.attach(this)
    }

    override fun onListenerDisconnected() {
        instance = null
        CallMonitor.detach()
        AppLog.i("Listener", "disconnected, asking to rebind")
        try {
            requestRebind(ComponentName(this, CallNotificationListener::class.java))
        } catch (_: Exception) {
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val n = sbn ?: return
        if (n.notification.category == Notification.CATEGORY_CALL && n.packageName != packageName) {
            if (CallContext.notifPkg != n.packageName) AppLog.i("Notif", "call notification from ${n.packageName}")
            CallContext.notifPkg = n.packageName
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        val n = sbn ?: return
        if (n.packageName == CallContext.notifPkg && n.notification.category == Notification.CATEGORY_CALL) {
            CallContext.notifPkg = null
        }
    }

    companion object {
        @Volatile var instance: CallNotificationListener? = null

        /** Earlier versions kept a "Watching for calls" foreground notification: clear what it left behind. */
        fun removeOldMonitorNotification(c: Context) {
            try {
                val nm = c.getSystemService(android.app.NotificationManager::class.java)
                nm.cancel(1)
                nm.deleteNotificationChannel("monitor")
            } catch (_: Exception) {
            }
        }

        /** A known calling app that has an ongoing notification right now (used when no call notification was seen). */
        fun knownActivePkg(): String? = try {
            instance?.activeNotifications
                ?.filter { KnownApps.names.containsKey(it.packageName) && it.isOngoing }
                ?.map { it.packageName }
                ?.firstOrNull()
        } catch (_: Exception) {
            null
        }

        fun isEnabled(c: Context): Boolean {
            val list = Settings.Secure.getString(c.contentResolver, "enabled_notification_listeners") ?: return false
            val me = ComponentName(c, CallNotificationListener::class.java)
            return list.split(':').any { ComponentName.unflattenFromString(it) == me }
        }
    }
}

/** Quick Settings tile: tap to start / stop a recording by hand. */
class RecordTile : TileService() {
    private val onChange: () -> Unit = { refresh() }

    override fun onStartListening() {
        Session.addListener(onChange)
        refresh()
    }

    override fun onStopListening() {
        Session.removeListener(onChange)
    }

    override fun onClick() {
        AppLog.init(this)
        Controls.toggleManual(this)
        refresh()
    }

    private fun refresh() {
        val t = qsTile ?: return
        t.state = if (Session.recording || Session.starting) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        t.label = if (Session.recording) "Stop recording" else "Record call"
        t.updateTile()
    }
}
