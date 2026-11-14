package com.mstudio.irecorder

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AppLog.init(this)
        CallNotificationListener.removeOldMonitorNotification(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "irecorder/native").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(status())
                "setMonitoring" -> {
                    Prefs.setMonitoring(this, call.argument<Boolean>("on") == true)
                    CallMonitor.apply()
                    result.success(null)
                }
                "toggleManual" -> { Controls.toggleManual(this); result.success(null) }
                "setApp" -> {
                    Prefs.setAppEnabled(this, call.argument<String>("pkg")!!, call.argument<Boolean>("on") == true)
                    result.success(null)
                }
                "setOtherApps" -> {
                    Prefs.setOtherApps(this, call.argument<Boolean>("on") == true)
                    result.success(null)
                }
                "previewDot" -> { result.success(OverlayDot.preview(this)) }
                "requestPermissions" -> {
                    requestPermissions(arrayOf(Manifest.permission.READ_PHONE_STATE), 1)
                    result.success(null)
                }
                "openNotificationAccess" -> { open(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS); result.success(null) }
                "openOverlay" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "openBattery" -> {
                    startActivity(
                        Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
                    )
                    result.success(null)
                }
                "getLogs" -> result.success(AppLog.tail())
                "clearLogs" -> { AppLog.clear(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun open(action: String) = startActivity(Intent(action))

    private fun granted(p: String) = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun status(): Map<String, Any?> {
        val pm = getSystemService(PowerManager::class.java)
        val apps = KnownApps.names.map { (pkg, name) ->
            mapOf("pkg" to pkg, "name" to name, "on" to Prefs.appEnabled(this, pkg))
        }
        return mapOf(
            "monitoring" to Prefs.monitoring(this),
            "listening" to CallMonitor.running(),
            "recording" to Session.recording,
            "starting" to Session.starting,
            "manual" to Session.manual,
            "app" to CallContext.label(Session.app),
            "startedAt" to Session.startedAt,
            "error" to Session.lastError,
            "nothingInstalled" to NothingRec.installed(this),
            "nothingVersion" to NothingRec.version(this),
            "phonePerm" to granted(Manifest.permission.READ_PHONE_STATE),
            "notifAccess" to CallNotificationListener.isEnabled(this),
            "overlayOk" to Settings.canDrawOverlays(this),
            "batteryOk" to pm.isIgnoringBatteryOptimizations(packageName),
            "otherApps" to Prefs.otherApps(this),
            "apps" to apps,
        )
    }
}
