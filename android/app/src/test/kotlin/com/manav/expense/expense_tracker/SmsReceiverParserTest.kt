package com.manav.expense.expense_tracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SmsReceiverParserTest {

    @Test
    fun acceptsSbiCardAndStandardIndianBusinessSenderIds() {
        assertTrue(SmsReceiver.isBusinessSender("SBICARD"))
        assertTrue(SmsReceiver.isBusinessSender("VM-SBICARD-S"))
        assertTrue(SmsReceiver.isBusinessSender("AX-HDFCBK-S"))
        assertFalse(SmsReceiver.isBusinessSender("+919876543210"))
        assertFalse(SmsReceiver.isBusinessSender("9876543210"))
    }

    @Test
    fun parsesExactSbiCreditCardBlinkitAlertWithSafetyTip() {
        val sms = """
            Dear Cardholder,

            This is to inform you that,

            Rs.464.30 spent on your SBI Credit Card ending 9277 at BLINKIT on 29/12/26. Trxn. not done by you? Report at https://sbicard.com/Dispute . If you have not authorized this transaction please contact the SBI Card helpline at 39 02 02 02 (prefix local STD code) or 1860 180 1290.
            Safe Banking Tip: Never share your Card Number, CVV, PIN, OTP, Internet Banking User ID, Password or URN with anyone, even if the caller claims to be a bank employee. Sharing these details can lead to unauthorized access to your account.
        """.trimIndent()

        val parsed = SmsReceiver.parseTransactionMessage(sms, "VM-SBICARD-S")

        assertNotNull(parsed)
        assertEquals(464.30, parsed!!.amount, 0.001)
        assertFalse(parsed.isCredit)
        assertEquals("expense", parsed.txType)
        assertEquals("Card", parsed.paymentMethod)
        assertEquals("BLINKIT", parsed.comment)
        assertEquals("Shopping", parsed.suggestedCategory)
    }

    @Test
    fun stillRejectsRealOtpMessagesContainingSbiKeywords() {
        val realOtp =
            "482910 is your OTP for Rs.464.30 spent on your SBI Credit Card ending 9277 at BLINKIT on 29/12/26. Do not share OTP with anyone."
        assertNull(SmsReceiver.parseTransactionMessage(realOtp, "VM-SBICARD-S"))
    }
}
