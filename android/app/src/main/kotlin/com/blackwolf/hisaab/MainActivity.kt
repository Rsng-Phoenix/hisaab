// Hisaab - personal money ledger. (c) 2026 BlackWolf.
package com.blackwolf.hisaab

import android.content.Intent
import android.os.Bundle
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
 */
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private var pendingAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        pendingAction = actionOf(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val action = actionOf(intent) ?: return
        channel?.invokeMethod("launchAction", action) ?: run { pendingAction = action }
    }

    private fun actionOf(intent: Intent?): String? {
        val data = intent?.data ?: return null
        if (data.scheme != "hisaab") return null
        return data.host
    }
}
