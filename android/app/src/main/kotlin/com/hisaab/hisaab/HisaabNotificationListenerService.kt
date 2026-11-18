package com.hisaab.hisaab

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.math.BigDecimal
import java.math.RoundingMode
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import org.json.JSONArray
import org.json.JSONObject

class HisaabNotificationListenerService : NotificationListenerService() {
    override fun onNotificationPosted(statusBarNotification: StatusBarNotification) {
        val preferences = getSharedPreferences(PREFERENCES_NAME, MODE_PRIVATE)
        if (!preferences.getBoolean("tracking_enabled", false)) return
        val allowedPackages = preferences.getStringSet("allowed_source_packages", emptySet())
            ?: emptySet()
        val packageName = statusBarNotification.packageName
        if (packageName !in allowedPackages) return

        val extras = statusBarNotification.notification.extras ?: return
        val title = extras.getCharSequence("android.title")?.toString()?.trim().orEmpty()
        val text = listOf(
            title,
            extras.getCharSequence("android.text")?.toString().orEmpty(),
            extras.getCharSequence("android.bigText")?.toString().orEmpty(),
            extras.getCharSequence("android.subText")?.toString().orEmpty()
        ).filter { it.isNotBlank() }.joinToString(" ")
        val amount = parseAmountMinor(text) ?: return
        val kind = parseDirection(text) ?: return
        val status = parseStatus(text)
        val timestamp = statusBarNotification.postTime
        val eventDate = Date(timestamp)
        val timezone = TimeZone.getDefault()
        val offsetMinutes = timezone.getOffset(timestamp) / 60_000
        val localDate = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).apply {
            timeZone = timezone
        }.format(eventDate)
        val candidate = JSONObject().apply {
            put("sourceApp", packageName)
            put("amountMinor", amount)
            put("currencyCode", "INR")
            put("kind", kind)
            put("status", status)
            put("occurredAt", SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.ROOT).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }.format(eventDate))
            put("occurredLocalOffsetMinutes", offsetMinutes)
            put("occurredTimezoneId", timezone.id)
            put("localDateKey", localDate)
            put("externalReference", hashReference(statusBarNotification.key))
            put("confidence", if (status == "successful") 0.8 else 0.6)
        }
        enqueue(candidate)
    }

    private fun parseAmountMinor(text: String): Long? {
        val match = AMOUNT_REGEX.find(text) ?: return null
        return try {
            BigDecimal(match.groupValues[1].replace(",", ""))
                .setScale(2, RoundingMode.UNNECESSARY)
                .movePointRight(2)
                .longValueExact()
                .takeIf { it > 0 }
        } catch (_: ArithmeticException) {
            null
        } catch (_: NumberFormatException) {
            null
        }
    }

    private fun parseDirection(text: String): String? {
        val lower = text.lowercase(Locale.ROOT)
        val incoming = INCOMING_WORDS.any { Regex("\\b$it\\b").containsMatchIn(lower) }
        val outgoing = OUTGOING_WORDS.any { Regex("\\b$it\\b").containsMatchIn(lower) }
        return when {
            incoming && !outgoing -> "income"
            outgoing && !incoming -> "expense"
            else -> null
        }
    }

    private fun parseStatus(text: String): String {
        val lower = text.lowercase(Locale.ROOT)
        return when {
            listOf("failed", "declined", "unsuccessful").any(lower::contains) -> "failed"
            listOf("pending", "processing").any(lower::contains) -> "pending"
            listOf("refund", "reversed").any(lower::contains) -> "refunded"
            listOf("successful", "completed", "received", "paid", "credited", "debited")
                .any(lower::contains) -> "successful"
            else -> "pending"
        }
    }

    private fun hashReference(value: String): String =
        MessageDigest.getInstance("SHA-256")
            .digest(value.toByteArray())
            .joinToString("") { "%02x".format(it) }

    private fun enqueue(candidate: JSONObject) {
        synchronized(queueLock) {
            val preferences = getSharedPreferences(PREFERENCES_NAME, MODE_PRIVATE)
            val candidates = JSONArray(preferences.getString("pending_candidates", "[]"))
            if (candidates.length() >= MAX_QUEUED_CANDIDATES) return
            candidates.put(candidate)
            preferences.edit().putString("pending_candidates", candidates.toString()).apply()
        }
    }

    companion object {
        const val PREFERENCES_NAME = "hisaab_notification_capture"
        const val MAX_QUEUED_CANDIDATES = 100
        val queueLock = Any()
        private val AMOUNT_REGEX = Regex(
            """(?:₹|INR|Rs\.?)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""",
            RegexOption.IGNORE_CASE
        )
        private val INCOMING_WORDS = listOf("received", "credited", "deposit", "refund")
        private val OUTGOING_WORDS = listOf("paid", "payment", "debited", "purchase", "sent", "spent")
    }
}
