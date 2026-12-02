package com.shajith.exsy

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream

/** A FragmentActivity so the fingerprint/PIN prompt (local_auth) can show. */
class MainActivity : FlutterFragmentActivity() {
    private val smsChannelName = "com.shajith.exsy/sms"
    private val notificationsChannelName = "com.shajith.exsy/notifications"
    private val upiChannelName = "com.shajith.exsy/upi"
    private val captureChannelName = "com.shajith.exsy/capture"
    private val smsPermissionRequest = 4201
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.shajith.exsy/key_safe")
            .setMethodCallHandler(KeySafe(this)::handle)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, upiChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "listUpiApps" -> result.success(listUpiApps())
                "appIcon" -> {
                    val targetPackage = call.argument<String>("package")
                    if (targetPackage == null) result.error("bad_args", "package is required", null)
                    else background(result) { appIcon(targetPackage) }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, notificationsChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "isNotificationAccessGranted" ->
                    result.success(NotificationManagerCompat.getEnabledListenerPackages(this).contains(packageName))
                "openNotificationSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, captureChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                // The inbox lives in the ":capture" process; see CaptureProvider.
                "pending" -> background(result) {
                    contentResolver.call(CaptureProvider.URI, "pending", null, null)?.getString("json") ?: "[]"
                }
                "acknowledge" -> {
                    val ids = ArrayList(call.argument<List<String>>("ids").orEmpty())
                    background(result) {
                        contentResolver.call(CaptureProvider.URI, "acknowledge", null, Bundle().apply { putStringArrayList("ids", ids) })
                        Unit
                    }
                }
                "isScreenReaderEnabled" -> result.success(isScreenReaderEnabled())
                "openScreenReaderSettings" -> {
                    openFirstAvailable(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(null)
                }
                "isIgnoringBatteryOptimizations" ->
                    result.success((getSystemService(POWER_SERVICE) as PowerManager).isIgnoringBatteryOptimizations(packageName))
                "requestIgnoreBatteryOptimizations" -> {
                    openFirstAvailable(
                        Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.fromParts("package", packageName, null)),
                        Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, smsChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasSmsPermission" -> result.success(hasSmsPermission())
                "requestSmsPermission" -> {
                    if (hasSmsPermission() && canReceiveSms()) {
                        result.success(true)
                    } else {
                        pendingPermissionResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.READ_SMS, Manifest.permission.RECEIVE_SMS),
                            smsPermissionRequest,
                        )
                    }
                }
                // Users who allowed reading SMS before exsy also caught them on
                // arrival: the two share a permission group, so Android grants
                // this one without asking again.
                "ensureReceiveSms" -> {
                    if (hasSmsPermission() && !canReceiveSms()) {
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECEIVE_SMS), smsPermissionRequest + 1)
                    }
                    result.success(canReceiveSms())
                }
                "openAppSettings" -> {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
                    )
                    result.success(null)
                }
                "readSmsSince" -> {
                    val since = (call.argument<Number>("sinceMillis") ?: 0).toLong()
                    // A month of inbox can be a few thousand rows; keep the query
                    // off the UI thread and hand the result back on it.
                    Thread {
                        val json = readBusinessSmsSince(since)
                        Handler(Looper.getMainLooper()).post { result.success(json) }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == smsPermissionRequest) {
            pendingPermissionResult?.success(
                grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED,
            )
            pendingPermissionResult = null
        }
    }

    /**
     * Every app that can take a UPI payment link - GPay, PhonePe, Paytm,
     * BHIM, bank apps: the apps whose received money needs an account.
     */
    private fun listUpiApps(): List<Map<String, String>> {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("upi://pay"))
        val activities = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(intent, 0)
        }
        return activities
            .map { mapOf("package" to it.activityInfo.packageName, "name" to it.loadLabel(packageManager).toString()) }
            .distinctBy { it["package"] }
    }

    /**
     * An installed app's launcher icon as a small PNG - shown on a
     * transaction exsy read from that app. Null when the app isn't on the
     * phone (or can't be seen: see <queries> in the manifest).
     */
    private fun appIcon(targetPackage: String): ByteArray? {
        val drawable = try {
            packageManager.getApplicationIcon(targetPackage)
        } catch (e: PackageManager.NameNotFoundException) {
            return null
        }
        val size = 96
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(Canvas(bitmap))
        return ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            bitmap.recycle()
            out.toByteArray()
        }
    }

    private fun hasSmsPermission() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED

    private fun canReceiveSms() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED

    /** Runs [work] off the UI thread and answers with its result on it. */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            val value = try {
                Result.success(work())
            } catch (e: Exception) {
                Result.failure(e)
            }
            Handler(Looper.getMainLooper()).post {
                value.fold({ result.success(if (it == Unit) null else it) }, { result.error("capture", it.message, null) })
            }
        }.start()
    }

    private fun isScreenReaderEnabled(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        val component = android.content.ComponentName(this, PaymentScreenReader::class.java)
        return enabled.split(':').any {
            android.content.ComponentName.unflattenFromString(it) == component
        }
    }

    /** Opens the first of [intents] this phone can handle. */
    private fun openFirstAvailable(vararg intents: Intent) {
        for (intent in intents) {
            try {
                startActivity(intent)
                return
            } catch (e: ActivityNotFoundException) {
                continue
            }
        }
    }

    /**
     * Only business senders (alphanumeric IDs like "JD-SBIUPI-S") ever leave
     * this method - messages from personal phone numbers are skipped here, so
     * they never reach Dart, the database, or the backend. Promotional
     * senders (TRAI's "-P" suffix) are skipped too.
     */
    private fun readBusinessSmsSince(sinceMillis: Long): String {
        val messages = JSONArray()
        if (!hasSmsPermission()) return messages.toString()

        contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
            "${Telephony.Sms.DATE} > ?",
            arrayOf(sinceMillis.toString()),
            "${Telephony.Sms.DATE} ASC",
        )?.use { cursor ->
            val addressIndex = cursor.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
            val bodyIndex = cursor.getColumnIndexOrThrow(Telephony.Sms.BODY)
            val dateIndex = cursor.getColumnIndexOrThrow(Telephony.Sms.DATE)
            while (cursor.moveToNext()) {
                val address = cursor.getString(addressIndex) ?: continue
                if (address.none { it.isLetter() } || address.endsWith("-P", ignoreCase = true)) continue
                messages.put(
                    JSONObject()
                        .put("address", address)
                        .put("body", cursor.getString(bodyIndex) ?: "")
                        .put("date", cursor.getLong(dateIndex)),
                )
            }
        }
        return messages.toString()
    }
}
