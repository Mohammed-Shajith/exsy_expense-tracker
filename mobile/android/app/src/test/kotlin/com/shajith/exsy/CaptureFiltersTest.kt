package com.shajith.exsy

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What may be stored on the phone at all - personal messages never. */
class CaptureFiltersTest {
    private val gpay = "com.google.android.apps.nbu.paisa.user"
    private val messages = "com.android.mms"
    private val sbiAlert = "Dear UPI user A/C X4321 debited by 130.00 on date 25Oct26 trf to I csk SHAWARMA " +
        "Refno 250427875867 If not u? call-1800111109 for other services-18001234-SBI"

    @Test
    fun `keeps a bank alert shown by the Messages app even with no rupee sign`() {
        assertTrue(CaptureFilters.keepNotification(messages, "CP-SBIUPI-S", sbiAlert))
        assertTrue(CaptureFilters.keepNotification(messages, "SBIUPI", sbiAlert))
        assertTrue(CaptureFilters.keepNotification("com.truecaller", "JD-SBIUPI-S", sbiAlert))
    }

    @Test
    fun `drops messages from people and other businesses in the Messages app`() {
        assertFalse(CaptureFilters.keepNotification(messages, "Ravi", "Sent you 500, debited by 500.00"))
        assertFalse(CaptureFilters.keepNotification(messages, "+919876543210", sbiAlert))
        assertFalse(CaptureFilters.keepNotification(messages, "Amma", "paid the rent"))
        assertFalse(CaptureFilters.keepNotification(messages, "JD-JIOINF-S", "Rs 399 recharge credited"))
        assertFalse(CaptureFilters.keepNotification(messages, "JD-SBIUPI-P", sbiAlert))
        assertFalse(CaptureFilters.keepNotification(messages, "CP-SBIUPI-S", "Your OTP is 123456"))
    }

    @Test
    fun `keeps UPI app notifications that mention rupees, not rewards`() {
        assertTrue(CaptureFilters.keepNotification(gpay, "Mr Rahul Verma paid you ₹40.00", "Tap to view."))
        assertFalse(CaptureFilters.keepNotification(gpay, "You earned a reward!", "Tap to reveal"))
        assertFalse(CaptureFilters.keepNotification("com.whatsapp", "Ravi", "paid you ₹40"))
    }

    @Test
    fun `keeps business SMS about money, never personal ones`() {
        assertTrue(CaptureFilters.keepSms("CP-SBIUPI-S", sbiAlert))
        assertFalse(CaptureFilters.keepSms("+919876543210", "debited by 500.00, send it back"))
        assertFalse(CaptureFilters.keepSms("Ravi", "paid you ₹40"))
        assertFalse(CaptureFilters.keepSms("JX-NEUTTN-P", "Rs 999 off, paid plans"))
    }

    @Test
    fun `GPay's success screen as accessibility reads it counts as a payment`() {
        val screen = listOf("₹1", "Paid to", "Vikram  S", "Banking name: Vikram  S", "25 October 2026, 11:19\u202fpm", "Share screenshot", "See details", "Done")
        assertTrue(PaymentScreens.isSuccess(screen))
        assertFalse(PaymentScreens.isSuccess(listOf("Pay ₹2.00", "To Vikram  S", "Enter your PIN")))
        val split = mutableListOf("₹", "2", "Paid to", "Vikram S")
        PaymentScreens.joinSplitAmounts(split)
        assertTrue(split.first() == "₹2" && PaymentScreens.isSuccess(split))
    }

    @Test
    fun `GPay's PIN, chat and failure screens as they read on Shajith's phone`() {
        val pin = "Logo | State Bank of India | Bank Name | Masked Account Number | Close | Pay ₹2.00 | To Vikram  S | " +
            "Enter your PIN | Never enter your UPI PIN to receive money | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 0 | Pay"
        val pinLines = pin.split(" | ")
        assertTrue(PaymentScreens.kind(pinLines) == PaymentScreens.Kind.PIN)
        assertFalse(PaymentScreens.keep(PaymentScreens.Kind.PIN, pinLines).any { it.matches(Regex("^\\d$")) })

        val chat = ("Back | Vikram Bose | +919000000000 | Call phone number | Show menu | Scratch card | Expired | " +
            "27 Sept, 10:18 pm | Payment to Vikram | ₹300 | Paid • 27 Sept | 11:01 pm | Payment to Vikram | testing 01 | ₹2 | " +
            "Paid • 11:01 pm | Payment to you | ₹2 | Paid • 11:03 pm | Pay | Send message").split(" | ")
        assertTrue(PaymentScreens.kind(chat) == PaymentScreens.Kind.CHAT)
        val kept = PaymentScreens.keep(PaymentScreens.Kind.CHAT, chat)
        assertFalse(kept.any { it.contains("+91") || it.contains("testing") || it == "Vikram Bose" })
        assertTrue(kept.contains("Paid • 11:01 pm") && kept.contains("₹2"))

        val failed = ("Paying Vikram S | Banking name: Vikram S | ₹2.00 | Add note | Your money has not been debited | " +
            "You've exceeded the bank limit for this payment. Retry with a smaller amount. | Retry | Dismiss").split(" | ")
        assertTrue(PaymentScreens.kind(failed) == PaymentScreens.Kind.FAILED)
    }

    @Test
    fun `GPay's history list keeps only its entries`() {
        val history = ("Back | Show menu | State Bank o... | Tap to expand options | Status | Tap to expand options | Date | " +
            "Tap to expand options | Amount | 2026 | October | + ₹6,913.10 | Vikram Bose | ₹1 debited | 25 October | " +
            "Bigsave Supermarket | ₹106 debited | 25 October | MYJIO | ₹49 debited | 14 October | KING INTERNET | ₹10 | " +
            "7 October | Failed | ANITA S | ₹10,000 credited | 5 October").split(" | ")
        assertTrue(PaymentScreens.kind(history) == PaymentScreens.Kind.HISTORY)
        val kept = PaymentScreens.keep(PaymentScreens.Kind.HISTORY, history)
        assertTrue(
            kept == listOf(
                "2026", "October", "Vikram Bose", "₹1 debited", "25 October", "Bigsave Supermarket", "₹106 debited",
                "25 October", "MYJIO", "₹49 debited", "14 October", "KING INTERNET", "₹10", "7 October", "Failed",
                "ANITA S", "₹10,000 credited", "5 October",
            ),
        )
    }

    @Test
    fun `a payment's details keep the time, account and UPI reference but not phone numbers or UPI IDs`() {
        val details = ("Back | Report user | Show menu | Vikram Bose | To Vikram Bose | + 9 1 • • • • • • 3 2 2 6 | ₹1 | " +
            "testing 04 | Pay again | Completed | 25 Oct 2026, 11:36 pm | State Bank of India ending with 2 1 5 0 | " +
            "Payment started | 25 Oct 2026, 11:36 pm | ₹1 was debited | 11:36 pm | ₹1 sent to Vikram Bose | 11:36 pm | " +
            "UPI transaction ID | 2 5 0 4 1 2 8 7 1 6 4 2 | To: BIG SAVE SUPERMARKET | ••••2605@okbizaxis | " +
            "From: A Test User (State Bank of India) | ••••prof@okicici on Google Pay | Google transaction ID | " +
            "C I C A g P j R g I 2 j E g").split(" | ")
        assertTrue(PaymentScreens.kind(details) == PaymentScreens.Kind.DETAILS)
        val kept = PaymentScreens.keep(PaymentScreens.Kind.DETAILS, details)
        assertTrue(kept.containsAll(listOf("To Vikram Bose", "₹1", "Completed", "25 Oct 2026, 11:36 pm", "UPI transaction ID", "2 5 0 4 1 2 8 7 1 6 4 2")))
        assertTrue(kept.contains("State Bank of India ending with 2 1 5 0"))
        assertFalse(kept.any { it.contains("@") || it.contains("+ 9 1") || it.contains("testing") || it.startsWith("From:") || it.startsWith("C I C") })
    }
}
