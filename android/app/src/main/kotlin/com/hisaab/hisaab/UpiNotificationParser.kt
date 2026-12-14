package com.hisaab.hisaab

import java.math.BigDecimal
import java.math.RoundingMode
import java.util.Locale

object UpiNotificationParser {
    private val AMOUNT_REGEX = Regex(
        """(?:₹|INR|Rs\.?)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""",
        RegexOption.IGNORE_CASE
    )
    private val PLAIN_AMOUNT_REGEX = Regex(
        """(?:amount|value)\s*(?:of\s*)?[:=-]?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""",
        RegexOption.IGNORE_CASE
    )
    private val PARTY_REGEX = Regex(
        """(?:to|from|at|by)\s+([A-Za-z0-9][A-Za-z0-9 .&_-]{1,60}?)(?=\s+(?:on|via|through|using|upto|for|₹|INR|Rs|ref|txn)|[.!])""",
        RegexOption.IGNORE_CASE
    )
    private val REFERENCE_REGEX = Regex(
        """(?:UPI(?:\s*ref(?:erence)?(?:\s*no)?|(?:\s*txn(?:\s*id)?))?|txn(?:\s*id)?|UTR)\s*[:=#-]?\s*([A-Za-z0-9]{6,35})""",
        RegexOption.IGNORE_CASE
    )

    fun parseAmountMinor(text: String, packageName: String): Long? {
        val match = AMOUNT_REGEX.find(text)
            ?: if (isUpiPackage(packageName)) {
                PLAIN_AMOUNT_REGEX.find(text)
            } else {
                null
            }
            ?: return null
        return try {
            BigDecimal(match.groupValues[1].replace(",", "").replace(" ", ""))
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

    fun parseDirection(text: String): String? {
        val lower = text.lowercase(Locale.ROOT)
        val incoming = INCOMING_WORDS.any { Regex("\\b$it\\b").containsMatchIn(lower) }
        val outgoing = OUTGOING_WORDS.any { Regex("\\b$it\\b").containsMatchIn(lower) }
        return when {
            incoming && !outgoing -> "income"
            outgoing && !incoming -> "expense"
            else -> null
        }
    }

    fun parseStatus(text: String): String {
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

    fun parseParty(text: String): String? =
        PARTY_REGEX.find(text)?.groupValues?.getOrNull(1)
            ?.trim()
            ?.trim('"', '(', ')', '.', ',')
            ?.takeIf { it.isNotBlank() }

    fun parseTransactionReference(text: String): String? =
        REFERENCE_REGEX.find(text)?.groupValues?.getOrNull(1)
            ?.replace(Regex("[^A-Za-z0-9]"), "")
            ?.takeIf { it.isNotBlank() }

    private fun isUpiPackage(packageName: String): Boolean =
        UPI_PACKAGE_NAMES.any { packageName.contains(it, ignoreCase = true) }

    private val UPI_PACKAGE_NAMES = listOf(
        "com.google.android.apps.nbu.paisa.user",
        "com.google.android.apps.nbu",
        "com.phonepe.app",
        "net.one97.paytm",
        "in.org.npci.upiapp",
        "com.navi",
        "navi"
    )
    private val INCOMING_WORDS = listOf("received", "credited", "deposit", "refund")
    private val OUTGOING_WORDS = listOf("paid", "payment", "debited", "purchase", "sent", "spent")
}
