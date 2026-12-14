package com.mstudio.irecorder

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pickResult: MethodChannel.Result? = null
    private var contactResult: MethodChannel.Result? = null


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
                "setBool" -> {
                    Prefs.setSwitch(this, call.argument<String>("key")!!, call.argument<Boolean>("on") == true)
                    CallMonitor.apply()
                    result.success(null)
                }
                "setInt" -> {
                    Prefs.setInt(this, call.argument<String>("key")!!, call.argument<Int>("value") ?: 0)
                    result.success(null)
                }
                "listScheduled" -> result.success(ScheduledCalls.asMaps(this))
                "saveScheduled" -> result.success(ScheduledCalls.put(this, call.arguments as Map<*, *>))
                "deleteScheduled" -> { ScheduledCalls.delete(this, (call.argument<Number>("id") ?: 0).toLong()); result.success(null) }
                "setScheduledDone" -> {
                    ScheduledCalls.setDone(this, (call.argument<Number>("id") ?: 0).toLong(), call.argument<Boolean>("done") == true)
                    result.success(null)
                }
                "snoozeScheduled" -> {
                    ScheduledCalls.snooze(this, (call.argument<Number>("id") ?: 0).toLong(), call.argument<Int>("minutes") ?: 10)
                    result.success(null)
                }
                "skipScheduled" -> { ScheduledCalls.skipNext(this, (call.argument<Number>("id") ?: 0).toLong()); result.success(null) }
                "callScheduledNow" -> { ScheduledCalls.callNow(this, (call.argument<Number>("id") ?: 0).toLong()); result.success(null) }
                "setSimForAll" -> result.success(ScheduledCalls.setSimForAll(this, call.argument<String>("simId") ?: ""))
                "getSims" -> result.success(ScheduledCalls.sims(this))
                "openExactAlarms" -> {
                    startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "importBackup" -> {
                    pickResult = result
                    startActivityForResult(
                        Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), REQ_BACKUP
                    )
                }
                "pickContact" -> {
                    contactResult = result
                    startActivityForResult(
                        Intent(Intent.ACTION_PICK, android.provider.ContactsContract.CommonDataKinds.Phone.CONTENT_URI), REQ_CONTACT
                    )
                }
                "previewDot" -> { result.success(OverlayDot.preview(this)) }
                "requestPermissions" -> {
                    requestPermissions(
                        arrayOf(
                            Manifest.permission.READ_PHONE_STATE,
                            Manifest.permission.READ_PHONE_NUMBERS,
                            Manifest.permission.CALL_PHONE,
                            Manifest.permission.READ_CALL_LOG,
                            Manifest.permission.POST_NOTIFICATIONS,
                        ), 1
                    )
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

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_CONTACT) {
            val r = contactResult ?: return
            contactResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                r.success(null)
                return
            }
            // The picker grants access to the one contact the user chose, so no contacts permission is needed.
            try {
                contentResolver.query(
                    uri,
                    arrayOf(
                        android.provider.ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                        android.provider.ContactsContract.CommonDataKinds.Phone.NUMBER,
                    ),
                    null, null, null
                )?.use { c ->
                    if (c.moveToFirst()) {
                        r.success(mapOf("name" to (c.getString(0) ?: ""), "number" to (c.getString(1) ?: "")))
                        return
                    }
                }
            } catch (e: Exception) {
                AppLog.i("Contacts", "could not read the picked contact: $e")
            }
            r.success(null)
            return
        }
        if (requestCode != REQ_BACKUP) return
        val r = pickResult ?: return
        pickResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            r.success(-1)
            return
        }
        try {
            val text = contentResolver.openInputStream(uri)!!.bufferedReader().use { it.readText() }
            r.success(ScheduledCalls.importBackup(this, text))
        } catch (e: Exception) {
            AppLog.i("Import", "could not read the backup: $e")
            r.error("import", "This file is not an iCaller backup", null)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        CallMonitor.permissionChanged()
    }

    companion object {
        private const val REQ_BACKUP = 4711
        private const val REQ_CONTACT = 4712
    }

    private fun open(action: String) = startActivity(Intent(action))

    private fun granted(p: String) = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun status(): Map<String, Any?> {
        val pm = getSystemService(PowerManager::class.java)
        val apps = KnownApps.names.map { (pkg, name) ->
            mapOf("pkg" to pkg, "name" to name, "on" to Prefs.appEnabled(this, pkg))
        }
        return mapOf(
            "version" to packageManager.getPackageInfo(packageName, 0).versionName,
            "simRecord" to Prefs.simRecord(this),
            "simIn" to Prefs.simIn(this),
            "simOut" to Prefs.simOut(this),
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
            "phonePerm" to (granted(Manifest.permission.READ_PHONE_STATE) && granted(Manifest.permission.READ_PHONE_NUMBERS) && granted(Manifest.permission.CALL_PHONE) &&
                granted(Manifest.permission.READ_CALL_LOG)),
            "notifPerm" to granted(Manifest.permission.POST_NOTIFICATIONS),
            "exactOk" to Alarms.exactAllowed(this),
            "pocketWait" to Prefs.pocketWait(this),
            "skipRecent" to Prefs.skipRecent(this),
            "redialOn" to Prefs.redialOn(this),
            "redialTries" to Prefs.redialTries(this),
            "redialGap" to Prefs.redialGapSec(this),
            "notifAccess" to CallNotificationListener.isEnabled(this),
            "overlayOk" to Settings.canDrawOverlays(this),
            "batteryOk" to pm.isIgnoringBatteryOptimizations(packageName),
            "otherApps" to Prefs.otherApps(this),
            "apps" to apps,
        )
    }
}
