package com.shajith.exsy

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

/**
 * Every candidate payment message caught on the phone - a UPI app's
 * notification, a bank alert shown by the Messages app, an SMS as it
 * arrives - waits here until the app has read it and acknowledged it.
 *
 * It is a database rather than an in-memory hand-off because the OS kills
 * and freezes exsy's process at will (realme does it every few minutes
 * with the screen off), and a message caught just before that must
 * survive. Items are only marked done once Flutter has saved or rejected
 * them, and done items are kept for a month so the same notification,
 * swept up again while it is still on screen, isn't processed twice.
 *
 * Only the ":capture" process opens it; the app goes through
 * [CaptureProvider].
 */
class CaptureInbox private constructor(context: Context) :
    SQLiteOpenHelper(context, "exsy_capture.db", null, 2) {

    companion object {
        private const val KEEP_DONE_MILLIS = 30L * 24 * 60 * 60 * 1000

        @Volatile private var instance: CaptureInbox? = null

        fun get(context: Context): CaptureInbox =
            instance ?: synchronized(this) {
                instance ?: CaptureInbox(context.applicationContext).also { instance = it }
            }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE inbox (
                id TEXT PRIMARY KEY,
                source TEXT NOT NULL,
                package TEXT,
                sender TEXT NOT NULL,
                body TEXT NOT NULL,
                at INTEGER NOT NULL,
                added_at INTEGER NOT NULL,
                done_at INTEGER,
                meta TEXT
            )
            """.trimIndent(),
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) db.execSQL("ALTER TABLE inbox ADD COLUMN meta TEXT")
    }

    /**
     * Keeps a message unless it's already here; returns whether it was new.
     * [source] is "notification" or "sms" ("screen" goes through
     * [addScreen]); [at] is when it was sent, posted or received. [meta]
     * is a JSON note of where it came from (a notification's key and
     * times), kept for working out repeats; it isn't part of its identity.
     */
    fun add(source: String, packageName: String?, sender: String, body: String, at: Long, meta: String? = null): Boolean {
        val values = ContentValues().apply {
            put("id", idFor(source, packageName, sender, body, at))
            put("source", source)
            put("package", packageName)
            put("sender", sender)
            put("body", body)
            put("at", at)
            put("added_at", System.currentTimeMillis())
            if (meta != null) put("meta", meta)
        }
        return writableDatabase.insertWithOnConflict("inbox", null, values, SQLiteDatabase.CONFLICT_IGNORE) != -1L
    }

    /**
     * Keeps a payment screen's text unless the same screen was kept
     * before - it's read every time it redraws. Given [identityTime] (a PIN
     * screen's start), it's the same screen only with that same time; else
     * a screen with no time on it (a failure screen) is the same one within
     * [repeatWindowMillis]; with 0, its text alone identifies it.
     */
    fun addScreen(
        packageName: String,
        body: String,
        at: Long,
        repeatWindowMillis: Long = 0,
        identityTime: Long? = null,
    ): Boolean {
        val bucket = identityTime ?: if (repeatWindowMillis > 0) at / repeatWindowMillis else 0
        val values = ContentValues().apply {
            put("id", idFor("screen", packageName, "", body, bucket))
            put("source", "screen")
            put("package", packageName)
            put("sender", "")
            put("body", body)
            put("at", at)
            put("added_at", System.currentTimeMillis())
        }
        return writableDatabase.insertWithOnConflict("inbox", null, values, SQLiteDatabase.CONFLICT_IGNORE) != -1L
    }

    /** Up to [limit] items not yet acknowledged, oldest first, as JSON. */
    fun pendingJson(limit: Int): String {
        val items = JSONArray()
        readableDatabase.query(
            "inbox",
            arrayOf("id", "source", "package", "sender", "body", "at", "meta"),
            "done_at IS NULL",
            null,
            null,
            null,
            "at ASC",
            limit.toString(),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                items.put(
                    JSONObject()
                        .put("id", cursor.getString(0))
                        .put("source", cursor.getString(1))
                        .put("package", cursor.getString(2) ?: JSONObject.NULL)
                        .put("sender", cursor.getString(3))
                        .put("body", cursor.getString(4))
                        .put("at", cursor.getLong(5))
                        .put("meta", cursor.getString(6) ?: JSONObject.NULL),
                )
            }
        }
        return items.toString()
    }

    /** Marks items as handled, and forgets ones handled over a month ago. */
    fun acknowledge(ids: List<String>) {
        val now = System.currentTimeMillis()
        val db = writableDatabase
        db.beginTransaction()
        try {
            val values = ContentValues().apply { put("done_at", now) }
            for (id in ids) db.update("inbox", values, "id = ?", arrayOf(id))
            db.delete("inbox", "done_at < ?", arrayOf((now - KEEP_DONE_MILLIS).toString()))
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    private fun idFor(source: String, packageName: String?, sender: String, body: String, at: Long): String {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(listOf(source, packageName ?: "", sender, body, at.toString()).joinToString("\u0000").toByteArray())
        return digest.take(16).joinToString("") { "%02x".format(it) }
    }
}
