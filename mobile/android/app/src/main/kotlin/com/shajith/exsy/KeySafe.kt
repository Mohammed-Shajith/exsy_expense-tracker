package com.shajith.exsy

import android.content.Context
import com.google.android.gms.auth.blockstore.Blockstore
import com.google.android.gms.auth.blockstore.DeleteBytesRequest
import com.google.android.gms.auth.blockstore.RetrieveBytesRequest
import com.google.android.gms.auth.blockstore.StoreBytesData
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Android's safe for the backup key when exsy's own lock is on: Google's
 * Block Store. What's kept is encrypted on the phone, and - with a screen
 * lock set - backed up end-to-end encrypted with the user's Google backup,
 * so it survives a reinstall and moves to a new phone restored from that
 * backup. Google can't read it.
 */
class KeySafe(context: Context) {
    private val client = Blockstore.getClient(context.applicationContext)

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isEndToEndEncryptionAvailable" ->
                client.isEndToEndEncryptionAvailable
                    .addOnSuccessListener { result.success(it) }
                    .addOnFailureListener { result.success(false) }
            "store" -> {
                val key = call.argument<String>("key")
                val bytes = call.argument<ByteArray>("bytes")
                if (key == null || bytes == null) {
                    result.error("bad_args", "key and bytes are required", null)
                    return
                }
                val data = StoreBytesData.Builder()
                    .setKey(key)
                    .setBytes(bytes)
                    .setShouldBackupToCloud(call.argument<Boolean>("backUp") ?: true)
                    .build()
                client.storeBytes(data)
                    .addOnSuccessListener { result.success(true) }
                    .addOnFailureListener { result.error("store", it.message, null) }
            }
            "retrieve" -> {
                val key = call.argument<String>("key") ?: return result.error("bad_args", "key is required", null)
                @Suppress("DEPRECATION")
                client.retrieveBytes(RetrieveBytesRequest.Builder().setKeys(listOf(key)).build())
                    .addOnSuccessListener { response -> result.success(response.blockstoreDataMap[key]?.bytes) }
                    .addOnFailureListener { result.success(null) }
            }
            "delete" -> {
                val key = call.argument<String>("key") ?: return result.error("bad_args", "key is required", null)
                client.deleteBytes(DeleteBytesRequest.Builder().setKeys(listOf(key)).build())
                    .addOnSuccessListener { result.success(it) }
                    .addOnFailureListener { result.success(false) }
            }
            else -> result.notImplemented()
        }
    }
}
