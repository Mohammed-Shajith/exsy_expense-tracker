package com.shajith.exsy

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

/**
 * Puts payment notifications on the capture inbox: UPI apps' "money
 * received" notifications, and bank alerts as the Messages app (or
 * Truecaller) shows them. See [CaptureFilters] for what's kept.
 *
 * The OS freezes and kills this service whenever it likes - realme does
 * with the screen off - and a notification posted meanwhile never reaches
 * [onNotificationPosted]. So whenever the service connects, and whenever
 * the app opens, it also sweeps every notification still on screen.
 */
class NotificationCaptureService : NotificationListenerService() {

    companion object {
        @Volatile private var connected: NotificationCaptureService? = null

        /**
         * Captures every notification on screen now. False when the listener
         * isn't connected; it's then asked to reconnect, which sweeps too.
         */
        fun sweep(context: Context): Boolean {
            val service = connected
            if (service == null) {
                requestRebind(ComponentName(context, NotificationCaptureService::class.java))
                return false
            }
            service.captureActive()
            return true
        }
    }

    override fun onListenerConnected() {
        connected = this
        LegacyQueue.migrate(this)
        captureActive()
    }

    override fun onListenerDisconnected() {
        connected = null
        requestRebind(ComponentName(this, NotificationCaptureService::class.java))
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = capture(sbn)

    private fun captureActive() {
        val active = try {
            activeNotifications
        } catch (e: SecurityException) {
            null
        } ?: return
        active.forEach(::capture)
    }

    private fun capture(sbn: StatusBarNotification) {
        val packageName = sbn.packageName
        if (packageName !in CaptureFilters.UPI_APPS && packageName !in CaptureFilters.SMS_APPS) return
        val notification = sbn.notification
        // "2 new messages" and the like; the real ones come separately.
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = notification.extras
        val title = (
            extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
                ?: extras.getCharSequence(Notification.EXTRA_TITLE)
            )?.toString()?.trim() ?: ""
        val sent = sentAt(notification.`when`, sbn.postTime)
        val meta = JSONObject()
            .put("key", sbn.key)
            .put("when", notification.`when`)
            .put("postTime", sbn.postTime)
            .toString()
        for ((text, at) in texts(extras, sent)) {
            if (!CaptureFilters.keepNotification(packageName, title, text)) continue
            CaptureInbox.get(this).add("notification", packageName, title, text, at, meta)
        }
    }

    /**
     * When the app says the notification is from - GPay re-posts a "paid
     * you" alert as a new notification, and its own time is what shows it's
     * the same one - unless that time can't be right; else when it was posted.
     */
    private fun sentAt(sent: Long, postTime: Long): Long =
        if (sent > 0 && sent <= postTime + 60_000 && postTime - sent < 2L * 24 * 60 * 60 * 1000) sent else postTime

    /**
     * Each message a notification holds, with when it was sent: a messaging
     * app's conversation lists them one by one; anything else is one text.
     */
    private fun texts(extras: Bundle, postTime: Long): List<Pair<String, Long>> {
        @Suppress("DEPRECATION")
        val messages = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        if (!messages.isNullOrEmpty()) {
            return messages.mapNotNull { message ->
                val bundle = message as? Bundle ?: return@mapNotNull null
                val text = bundle.getCharSequence("text")?.toString() ?: return@mapNotNull null
                text to (bundle.getLong("time").takeIf { it > 0 } ?: postTime)
            }
        }
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: extras.getCharSequence(Notification.EXTRA_TEXT))
            ?.toString()
        val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.map { it.toString() }.orEmpty()
        return (listOfNotNull(text) + lines).filter { it.isNotBlank() }.distinct().map { it to postTime }
    }
}

/** The SharedPreferences queue earlier builds used, moved onto the inbox once. */
object LegacyQueue {
    private const val PREFS_NAME = "exsy_notification_queue"
    private const val QUEUE_KEY = "queue"

    @Synchronized
    fun migrate(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(QUEUE_KEY, null) ?: return
        val queue = try {
            JSONArray(raw)
        } catch (e: Exception) {
            JSONArray()
        }
        val inbox = CaptureInbox.get(context)
        for (i in 0 until queue.length()) {
            val item = queue.optJSONObject(i) ?: continue
            inbox.add(
                "notification",
                item.optString("package"),
                item.optString("title"),
                item.optString("text"),
                item.optLong("postTime"),
            )
        }
        prefs.edit().remove(QUEUE_KEY).commit()
    }
}
