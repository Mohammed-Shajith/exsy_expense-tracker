package com.shajith.exsy

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * Catches bank SMS the moment they arrive. Reading the inbox later isn't
 * enough: some phones' Messages apps (realme's among them) show an alert
 * without storing it where other apps can read it.
 *
 * Only business senders' messages that mention money reach the capture
 * inbox; texts from people are dropped here, unread.
 */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        val receivedAt = System.currentTimeMillis()
        // A long message arrives as several parts in one broadcast.
        parts.groupBy { it.originatingAddress ?: "" }.forEach { (sender, messages) ->
            val body = messages.joinToString("") { it.messageBody ?: "" }
            if (!CaptureFilters.keepSms(sender, body)) return@forEach
            CaptureInbox.get(context).add("sms", null, sender, body, receivedAt)
        }
    }
}
