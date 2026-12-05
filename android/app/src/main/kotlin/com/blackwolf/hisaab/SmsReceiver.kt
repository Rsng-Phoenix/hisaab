// Hisaab - personal money ledger. (c) 2026 BlackWolf.
package com.blackwolf.hisaab

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * Android wakes this only when an SMS arrives; nothing runs in between, so it costs no battery
 * while waiting. Anything that isn't from a business sender with an amount word stops here,
 * before Flutter starts. Bank-looking SMS go to [SmsBridge].
 */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        if (!SmsBridge.enabled(context)) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        // A long SMS arrives in parts: join them per sender.
        val bodies = LinkedHashMap<String, StringBuilder>()
        for (p in parts) {
            val from = p.originatingAddress ?: continue
            bodies.getOrPut(from) { StringBuilder() }.append(p.messageBody ?: "")
        }
        val now = System.currentTimeMillis()
        val msgs = bodies.mapNotNull { (from, text) ->
            val body = text.toString()
            if (SmsBridge.looksLikeBank(from, body)) SmsBridge.Sms(from, body, now) else null
        }
        if (msgs.isEmpty()) return
        val pending = goAsync()
        SmsBridge.deliver(context.applicationContext, msgs) { pending.finish() }
    }
}
