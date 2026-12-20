package com.hisaab.hisaab

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import android.provider.Settings
import org.json.JSONArray
import org.json.JSONObject
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.hisaab.local/notifications"
    private val preferencesName = "hisaab_notification_capture"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "permissionStatus" -> result.success(
                        when {
                            hasNotificationListenerAccess() -> "granted"
                            preferences().getBoolean("access_requested", false) -> "denied"
                            else -> "not_requested"
                        }
                    )
                    "trackingAvailable" -> result.success(true)
                    "setTrackingEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled")
                        if (enabled == null) {
                            result.error("invalid_argument", "enabled is required.", null)
                        } else {
                            val saved = preferences().edit()
                                .putBoolean("tracking_enabled", enabled)
                                .commit()
                            if (!saved) {
                                result.error(
                                    "preference_write_failed",
                                    "Could not save notification tracking preference.",
                                    null
                                )
                            } else {
                                if (!enabled && !clearPendingCandidates()) {
                                    result.error(
                                        "preference_write_failed",
                                        "Tracking was disabled, but pending notifications could not be cleared.",
                                        null
                                    )
                                } else {
                                    result.success(null)
                                }
                            }
                        }
                    }
                    "listSourceApps" -> result.success(listSourceApps())
                    "getAllowedSourcePackages" -> result.success(
                        preferences().getStringSet("allowed_source_packages", emptySet())
                            ?.toList()
                    )
                    "setAllowedSourcePackages" -> {
                        val packageNames = call.argument<List<String>>("packageNames")
                        if (packageNames == null) {
                            result.error("invalid_argument", "packageNames is required.", null)
                        } else {
                            val saved = preferences().edit()
                                .putStringSet("allowed_source_packages", packageNames.toSet())
                                .commit()
                            if (!saved) {
                                result.error(
                                    "preference_write_failed",
                                    "Could not save notification source app selection.",
                                    null
                                )
                            } else {
                                result.success(null)
                            }
                        }
                    }
                    "drainPendingCandidates" -> {
                        synchronized(HisaabNotificationListenerService.queueLock) {
                            val stored = preferences().getString("pending_candidates", "[]") ?: "[]"
                            result.success(JSONArray(stored).let { array ->
                                (0 until array.length()).map { array.getJSONObject(it).toMap() }
                            })
                        }
                    }
                    "acknowledgePendingCandidates" -> {
                        val references = call.argument<List<String>>("externalReferences")
                        if (references == null) {
                            result.error("invalid_argument", "externalReferences is required.", null)
                        } else {
                            synchronized(HisaabNotificationListenerService.queueLock) {
                                val stored = preferences().getString("pending_candidates", "[]") ?: "[]"
                                val acknowledged = references.toSet()
                                val remaining = JSONArray()
                                val array = JSONArray(stored)
                                for (index in 0 until array.length()) {
                                    val item = array.getJSONObject(index)
                                    if (item.optString("externalReference") !in acknowledged) {
                                        remaining.put(item)
                                    }
                                }
                                val saved = preferences().edit()
                                    .putString("pending_candidates", remaining.toString())
                                    .commit()
                                if (!saved) {
                                    result.error(
                                        "preference_write_failed",
                                        "Could not save acknowledged notification candidates.",
                                        null
                                    )
                                    return@setMethodCallHandler
                                }
                            }
                            result.success(null)
                        }
                    }
                    "showBudgetAlert" -> {
                        val title = call.argument<String>("title") ?: "HISAAB budget alert"
                        val body = call.argument<String>("body")
                            ?: "A budget threshold or limit was reached."
                        showBudgetAlert(title, body)
                        result.success(null)
                    }
                    "openSettings" -> {
                        try {
                            startActivity(
                                Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                            )
                            val saved = preferences().edit()
                                .putBoolean("access_requested", true)
                                .commit()
                            if (saved) {
                                result.success(null)
                            } else {
                                result.error(
                                    "preference_write_failed",
                                    "Notification settings opened, but the access state could not be saved.",
                                    null
                                )
                            }
                        } catch (error: ActivityNotFoundException) {
                            result.error(
                                "settings_unavailable",
                                "Notification access settings are unavailable.",
                                null
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun preferences() = getSharedPreferences(preferencesName, MODE_PRIVATE)

    private fun clearPendingCandidates(): Boolean {
        synchronized(HisaabNotificationListenerService.queueLock) {
            return preferences().edit().remove("pending_candidates").commit()
        }
    }

    private fun showBudgetAlert(title: String, body: String) {
        val channelId = "hisaab_budget_alerts"
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                "Budget alerts",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Local alerts when budgets reach thresholds or limits"
            }
            manager.createNotificationChannel(channel)
        }
        val notification = NotificationCompat.Builder(this, channelId)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .build()
        NotificationManagerCompat.from(this).notify(
            System.currentTimeMillis().toInt(),
            notification
        )
    }

    private fun listSourceApps(): List<Map<String, String>> {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val activities = packageManager.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
        return activities
            .map { it.activityInfo.packageName to it.loadLabel(packageManager).toString() }
            .filter { it.first != packageName }
            .distinctBy { it.first }
            .sortedBy { it.second.lowercase() }
            .map { (packageName, label) ->
                mapOf("packageName" to packageName, "label" to label)
            }
    }

    private fun hasNotificationListenerAccess(): Boolean {
        val enabledListeners = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        return enabledListeners.split(':').any { flattened ->
            ComponentName.unflattenFromString(flattened)?.packageName == packageName
        }
    }

    private fun JSONObject.toMap(): Map<String, Any?> =
        keys().asSequence().associateWith { key -> get(key).let { if (it == JSONObject.NULL) null else it } }
}
