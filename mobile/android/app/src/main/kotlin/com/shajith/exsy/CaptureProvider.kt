package com.shajith.exsy

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import android.os.Bundle

/**
 * The app's way into the capture inbox. The notification listener, the GPay
 * reader and the SMS receiver run in a small process of their own
 * (":capture"): the phone kills a big app with a Flutter engine in it far
 * sooner than a small process an accessibility service is bound to - realme
 * killed exsy three seconds after the user switched to GPay, in the middle
 * of a payment. Only that process touches the inbox; the app calls in here.
 */
class CaptureProvider : ContentProvider() {

    companion object {
        val URI: Uri = Uri.parse("content://com.shajith.exsy.capture")

        /** Kept well under the 1 MB a cross-process call can carry. */
        private const val MAX_BATCH = 300
    }

    override fun onCreate() = true

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle? {
        val context = context ?: return null
        val inbox = CaptureInbox.get(context)
        return when (method) {
            // Sweeps the notifications on screen first, so anything the
            // listener missed is in the batch.
            "pending" -> {
                LegacyQueue.migrate(context)
                NotificationCaptureService.sweep(context)
                Bundle().apply { putString("json", inbox.pendingJson(MAX_BATCH)) }
            }
            "acknowledge" -> {
                inbox.acknowledge(extras?.getStringArrayList("ids").orEmpty())
                Bundle()
            }
            else -> null
        }
    }

    // Only [call] is used; this isn't a data provider.
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, sortOrder: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, args: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?) = 0
}
