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

    @Test
    fun parsesBobDrFromAndCrToUpiAsExpenseNotCredit() {
        val bobDebit =
            "Rs.43.00 Dr. from A/C XXXXXX6513 and Cr. to paytm-8774066@ptybl. Ref:244001616398. AvlBal:Rs19201.76(2026:12:30 06:10:57). Not you? Call 18005700/5000-BOB"

        val parsed = SmsReceiver.parseTransactionMessage(bobDebit, "VM-BOBTXN-S")

        assertNotNull(parsed)
        assertEquals(43.00, parsed!!.amount, 0.001)
        assertFalse(parsed.isCredit)
        assertEquals("expense", parsed.txType)
        assertEquals("UPI", parsed.paymentMethod)
        assertEquals("paytm-8774066@ptybl", parsed.comment)
        assertNotNull(parsed.referenceDigest)
    }

    @Test
    fun parsesGenuineCrToAccountAsIncome() {
        val bobCredit =
            "Rs.5000.00 Cr. to A/C XXXXXX6513 by transfer. Ref:244001616399. AvlBal:Rs24201.76"

        val parsed = SmsReceiver.parseTransactionMessage(bobCredit, "VM-BOBTXN-S")

        assertNotNull(parsed)
        assertEquals(5000.00, parsed!!.amount, 0.001)
        assertTrue(parsed.isCredit)
        assertEquals("income", parsed.txType)
    }

    @Test
    fun ignoresAxisMakeMyTripPromoAndHdfcSmartEmiOffer() {
        val axisPromo =
            "Earn MakeMyTrip vouchers worth up to INR 20,000* every month on international spends, including a bonus voucher of INR 2,000* on 3 or more in-store purchases using your Axis Bank Credit Card. To participate, give a missed call on +91 91529 72125. Valid till 31/01/27. *T&C https://Axbk.in/AXISMR/XZt748DKnPT"
        val hdfcSmartEmi =
            "HDFC Bank Credit Card xx6706 Update: Convert Rs.3853 spend to SmartEMI. Interest rate reduced to 1.25% p.m.: https://1.hdfc.bank.in/HDFCBK/a/ksIpc T&C"

        assertNull(SmsReceiver.parseTransactionMessage(axisPromo, "AX-AXISBK-S"))
        assertNull(SmsReceiver.parseTransactionMessage(hdfcSmartEmi, "AX-HDFCBK-S"))
    }

    @Test
    fun parsesMajorIndianBankDebitFormatsCorrectly() {
        val icici = SmsReceiver.parseTransactionMessage(
            "ICICI Bank Account XX891 is debited with Rs 350.00 on 17-Dec-26 by UPI-Swiggy (Utr: 632194851234). Bal: Rs 5,120.40.",
            "VM-ICICIB-S",
        )
        assertNotNull(icici)
        assertEquals(350.00, icici!!.amount, 0.001)
        assertFalse(icici.isCredit)
        assertEquals("UPI", icici.paymentMethod)
        assertEquals("Swiggy", icici.comment)
        assertEquals("Food & Dining", icici.suggestedCategory)

        val iciciCard = SmsReceiver.parseTransactionMessage(
            "INR 44.00 spent using ICICI Bank Card XX9100 on 21-Sep-24 on IND*Amazon. Avl Limit: INR 8,811.73. If not you, call 1800 1080/SMS BLOCK 9100 to 5676766.",
            "VM-ICICIB-S",
        )
        assertNotNull(iciciCard)
        assertEquals(44.00, iciciCard!!.amount, 0.001)
        assertEquals("Card", iciciCard.paymentMethod)
        assertEquals("IND*Amazon", iciciCard.comment)
        assertEquals("Shopping", iciciCard.suggestedCategory)

        val idfc = SmsReceiver.parseTransactionMessage(
            "Your IDFC FIRST Bank A/C XX5512 is debited by INR 890.00 on 17-Dec-26 towards APOLLO PHARMACY UPI Ref 619283746123. Bal INR 31,400.00",
            "AD-IDFCFB-S",
        )
        assertNotNull(idfc)
        assertEquals(890.00, idfc!!.amount, 0.001)
        assertEquals("APOLLO PHARMACY", idfc.comment)
        assertEquals("Health & Wellness", idfc.suggestedCategory)

        val indusind = SmsReceiver.parseTransactionMessage(
            "Rs. 1,499.00 spent on IndusInd Bank Credit Card 9423 at Mobikwik is Approved. Available Limit: INR 9,649.02.",
            "VM-INDUSB-S",
        )
        assertNotNull(indusind)
        assertEquals(1499.00, indusind!!.amount, 0.001)
        assertEquals("Card", indusind.paymentMethod)
        assertEquals("Mobikwik", indusind.comment)
    }

    @Test
    fun rejectsPromotionalSenderIdsBillRemindersAndLoanPitches() {
        assertFalse(SmsReceiver.isBusinessSender("AD-HDFCBK-P"))
        assertNull(
            SmsReceiver.parseTransactionMessage(
                "Rs. 500.00 spent on HDFC Bank Card XX55 at ZOMATO",
                "AD-HDFCBK-P",
            ),
        )
        val spamSamples = listOf(
            "Dear Customer, you have a pre-approved personal loan of up to Rs.5,00,000 at a special interest rate starting @ 10.49%. T&C Apply",
            "Great News! Your ICICI Bank Coral Credit Card limit is eligible for an upgrade to Rs.3,50,000. Reply UPGRADE now.",
            "Convert your SBI Credit Card purchases into easy EMIs starting at Rs.1,800/month. SMS 'EMI' to 567676",
            "Dear Cardholder, total dues for HDFC Bank Credit Card ending 9812 are Rs.24,540.00, due on 15-Jan-2027. Ignore if paid.",
            "Reminder: Your loan installment of Rs.14,200 for account loan #LN9842 is due on 10-01-2027. Please keep funds ready for auto-debit (NACH)",
            "Dear Customer, your EMI of Rs.8,500 for Loan A/C ending 5512 could not be processed due to insufficient funds.",
        )
        for (msg in spamSamples) {
            assertNull(SmsReceiver.parseTransactionMessage(msg, "VM-HDFCBK-S"))
        }
    }
}
