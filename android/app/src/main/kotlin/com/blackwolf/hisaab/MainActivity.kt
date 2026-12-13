// Hisaab - personal money ledger. (c) 2026 BlackWolf.
package com.blackwolf.hisaab

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.provider.Telephony
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * FlutterFragmentActivity (needed by the fingerprint / screen-lock prompt).
 * Small native helpers on channel "hisaab/native":
 *  - brightness(level | null): full brightness while a UPI QR is on screen, then back to normal
 *  - secure(bool): hide Hisaab's content from the recent-apps screen and screenshots
 *  - takeLaunchAction(): what the Quick Settings tile / shortcut asked for ("add"), once
 *  - Bank SMS: smsPermission / requestSmsPermission / openAppSettings / setSmsEnabled / readSms(since)
 * Channel "hisaab/sms": appReady -> new SMS go to this running app instead of a background engine.
 */
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private var pendingAction: String? = null
    private var smsChannel: MethodChannel? = null
    private var permissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        pendingAction = actionOf(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Island.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hisaab/native")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "brightness" -> {
                    val level = call.argument<Double>("level")
                    val lp = window.attributes
                    lp.screenBrightness = level?.toFloat()
                        ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    window.attributes = lp
                    result.success(null)
                }
                "secure" -> {
                    if (call.argument<Boolean>("on") == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                "takeLaunchAction" -> {
                    result.success(pendingAction)
                    pendingAction = null
                }
                "smsPermission" -> result.success(smsPermissionState())
                "requestSmsPermission" -> {
                    if (smsGranted()) {
                        result.success("granted")
                    } else {
                        permissionResult?.success(smsPermissionState())
                        permissionResult = result
                        requestPermissions(SMS_PERMISSIONS, SMS_REQUEST)
                    }
                }
                "openAppSettings" -> {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                    result.success(null)
                }
                "setSmsEnabled" -> {
                    SmsBridge.setEnabled(this, call.argument<Boolean>("on") == true)
                    result.success(null)
                }
                "readSms" -> readSms(call.argument<Number>("since")?.toLong() ?: 0L, result)
                else -> result.notImplemented()
            }
        }
        val sms = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hisaab/sms")
        smsChannel = sms
        sms.setMethodCallHandler { call, result ->
            if (call.method == "appReady") {
                SmsBridge.appChannel = sms
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (SmsBridge.appChannel === smsChannel) SmsBridge.appChannel = null
        smsChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        if (SmsBridge.appChannel === smsChannel) SmsBridge.appChannel = null
        super.onDestroy()
    }

    private fun smsGranted() = SMS_PERMISSIONS.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    /** "granted", "ask" (Android will show the prompt) or "blocked" (denied twice, or restricted for sideloaded apps). */
    private fun smsPermissionState(): String = when {
        smsGranted() -> "granted"
        SMS_PERMISSIONS.any { shouldShowRequestPermissionRationale(it) } -> "ask"
        getSharedPreferences("hisaab_sms", MODE_PRIVATE).getBoolean("asked", false) -> "blocked"
        else -> "ask"
    }

    @Deprecated("Still the way FlutterFragmentActivity receives permission results")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != SMS_REQUEST) return
        getSharedPreferences("hisaab_sms", MODE_PRIVATE).edit().putBoolean("asked", true).apply()
        permissionResult?.success(smsPermissionState())
        permissionResult = null
    }

    /** Past SMS for the catch-up list: only bank-looking ones since [since] (ms), read off the main thread. */
    private fun readSms(since: Long, result: MethodChannel.Result) {
        if (!smsGranted()) {
            result.success(emptyList<Map<String, Any>>())
            return
        }
        val main = Handler(Looper.getMainLooper())
        Thread {
            val out = ArrayList<Map<String, Any>>()
            try {
                contentResolver.query(
                    Telephony.Sms.Inbox.CONTENT_URI,
                    arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
                    "${Telephony.Sms.DATE} >= ?",
                    arrayOf(since.toString()),
                    "${Telephony.Sms.DATE} DESC",
                )?.use { c ->
                    while (c.moveToNext()) {
                        val address = c.getString(0) ?: continue
                        val body = c.getString(1) ?: continue
                        if (SmsBridge.looksLikeBank(address, body)) {
                            out.add(mapOf("address" to address, "body" to body, "at" to c.getLong(2)))
                        }
                    }
                }
            } catch (_: Exception) {
                // Permission revoked mid-read or provider unavailable: return what we have.
            }
            main.post { result.success(out) }
        }.start()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val action = actionOf(intent) ?: return
        channel?.invokeMethod("launchAction", action) ?: run { pendingAction = action }
    }

    companion object {
        private val SMS_PERMISSIONS = arrayOf(Manifest.permission.RECEIVE_SMS, Manifest.permission.READ_SMS)
        private const val SMS_REQUEST = 7301
    }

    private fun actionOf(intent: Intent?): String? {
        val data = intent?.data ?: return null
        if (data.scheme != "hisaab") return null
        // hisaab://add -> "add"; hisaab://entry/GID (a tapped Live Update) -> "entry:GID"
        val path = data.path?.trim('/').orEmpty()
        return if (path.isEmpty()) data.host else "${data.host}:$path"
    }
}
