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
                            preferences().edit().putBoolean("tracking_enabled", enabled).apply()
                            if (!enabled) clearPendingCandidates()
                            result.success(null)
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
                            preferences().edit()
                                .putStringSet("allowed_source_packages", packageNames.toSet())
                                .apply()
                            result.success(null)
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
                                preferences().edit()
                                    .putString("pending_candidates", remaining.toString())
                                    .apply()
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
                            preferences().edit().putBoolean("access_requested", true).apply()
                            startActivity(
                                Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                            )
                            result.success(null)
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

    private fun clearPendingCandidates() {
        synchronized(HisaabNotificationListenerService.queueLock) {
            preferences().edit().remove("pending_candidates").apply()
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
