package com.hisaab.hisaab

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UpiNotificationParserTest {
    @Test
    fun parsesGPayPayment() {
        val text = "Paid ₹1,234.50 to Swiggy using Google Pay. UPI Ref 123456789012"
        assertEquals(123450L, UpiNotificationParser.parseAmountMinor(text, "com.google.android.apps.nbu.paisa.user"))
        assertEquals("expense", UpiNotificationParser.parseDirection(text))
        assertEquals("successful", UpiNotificationParser.parseStatus(text))
        assertEquals("123456789012", UpiNotificationParser.parseTransactionReference(text))
    }

    @Test
    fun parsesNaviCredit() {
        val text = "₹750.25 credited to your Navi account"
        assertEquals(75025L, UpiNotificationParser.parseAmountMinor(text, "com.navi"))
        assertEquals("income", UpiNotificationParser.parseDirection(text))
        assertEquals("successful", UpiNotificationParser.parseStatus(text))
    }

    @Test
    fun keepsFailuresPending() {
        val text = "Payment of ₹99 failed"
        assertEquals("failed", UpiNotificationParser.parseStatus(text))
        assertEquals("expense", UpiNotificationParser.parseDirection(text))
    }

    @Test
    fun rejectsNonPaymentText() {
        assertNull(UpiNotificationParser.parseAmountMinor("Your OTP is 123456", "com.google.android.apps.nbu"))
        assertNull(UpiNotificationParser.parseDirection("Your account balance is ₹500"))
    }
}
