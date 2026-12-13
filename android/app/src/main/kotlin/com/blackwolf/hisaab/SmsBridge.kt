// Hisaab - personal money ledger. (c) 2026 BlackWolf.
package com.blackwolf.hisaab

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Hands bank SMS to the Dart side (lib/services/sms_service.dart), which owns every rule.
 *
 * - Hisaab already running: the SMS goes to that app, so only one part of the app writes the database.
 * - Hisaab closed: a Flutter engine starts without any screen, runs `smsMain` in lib/main.dart,
 *   and is destroyed as soon as Dart says it is done (a second or two, a few times a day).
 *
 * Channel "hisaab/sms": take -> pending SMS list; done -> true if more arrived meanwhile.
 */
object SmsBridge {
    data class Sms(val address: String, val body: String, val at: Long) {
        fun toMap(): Map<String, Any> = mapOf("address" to address, "body" to body, "at" to at)
    }

    private const val PREFS = "hisaab_sms"
    private const val KEY_ON = "on"
    private const val SAFETY_MS = 9_000L // a broadcast receiver must finish well inside Android's limit

    /** Mirror of Settings > Bank SMS, so nothing starts while it is off. */
    fun enabled(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_ON, false)

    fun setEnabled(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_ON, on).apply()
    }

    private val header = Regex("^(?:[A-Za-z]{2}-)?[A-Za-z0-9]{3,9}(?:-[A-Za-z])?$")
    private val numeric = Regex("^\\+?\\d+$")
    private val moneyWord = Regex(
        "(?i)(debit|credit|\\bdr\\.|\\bcr\\.|paid|received|sent|spent|withdrawn|deducted)"
    )

    /** Cheap first look: a business sender (not promo / government) and an amount word with a digit. */
    fun looksLikeBank(address: String, body: String): Boolean {
        val a = address.trim()
        if (!header.matches(a) || numeric.matches(a)) return false
        if (a.endsWith("-P", ignoreCase = true) || a.endsWith("-G", ignoreCase = true)) return false
        return body.any { it.isDigit() } && moneyWord.containsMatchIn(body)
    }

    /** Set by the running app once its Dart side listens (MainActivity, "appReady"). */
    @Volatile
    var appChannel: MethodChannel? = null

    private val main = Handler(Looper.getMainLooper())
    private val queue = ArrayDeque<Sms>()
    private val waiters = mutableListOf<() -> Unit>()
    private var engine: FlutterEngine? = null

    /** Called on the main thread by [SmsReceiver]. [done] lets Android put the app back to sleep. */
    fun deliver(ctx: Context, msgs: List<Sms>, done: () -> Unit) {
        val app = appChannel
        if (app != null) {
            var left = msgs.size
            for (m in msgs) {
                app.invokeMethod("sms", m.toMap(), object : MethodChannel.Result {
                    override fun success(result: Any?) = step()
                    override fun error(code: String, msg: String?, details: Any?) = fallback()
                    override fun notImplemented() = fallback()
                    private fun fallback() {
                        appChannel = null
                        runHeadless(ctx, listOf(m)) {}
                        step()
                    }
                    private fun step() {
                        left--
                        if (left == 0) done()
                    }
                })
            }
            return
        }
        runHeadless(ctx, msgs, done)
    }

    private fun runHeadless(ctx: Context, msgs: List<Sms>, done: () -> Unit) {
        queue.addAll(msgs)
        waiters.add(done)
        if (engine != null) return // the running engine picks these up on its next "take"
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(ctx)
            loader.ensureInitializationComplete(ctx, null)
            val e = FlutterEngine(ctx) // registers the app's plugins (database, notifications)
            engine = e
            Island.register(e.dartExecutor.binaryMessenger, ctx.applicationContext)
            MethodChannel(e.dartExecutor.binaryMessenger, "hisaab/sms").setMethodCallHandler { call, res ->
                when (call.method) {
                    "take" -> {
                        val list = queue.map { it.toMap() }
                        queue.clear()
                        res.success(list)
                    }
                    "done" -> {
                        val more = queue.isNotEmpty()
                        res.success(more)
                        if (!more) finish()
                    }
                    else -> res.notImplemented()
                }
            }
            e.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "smsMain")
            )
            main.postDelayed({ finish() }, SAFETY_MS)
        } catch (t: Throwable) {
            finish() // never crash on an SMS; the catch-up in Settings can pick it up later
        }
    }

    private fun finish() {
        main.removeCallbacksAndMessages(null)
        engine?.destroy()
        engine = null
        queue.clear()
        val w = waiters.toList()
        waiters.clear()
        w.forEach { it() }
    }
}
