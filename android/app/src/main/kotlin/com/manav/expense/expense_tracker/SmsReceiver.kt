package com.manav.expense.expense_tracker

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Telephony
import androidx.core.app.NotificationCompat
import java.util.Locale
import java.util.regex.Pattern

class SmsReceiver : BroadcastReceiver() {

    internal data class ParsedSmsData(
        val amount: Double,
        val isCredit: Boolean,
        val txType: String,
        val paymentMethod: String,
        val comment: String,
        val suggestedCategory: String,
        val referenceDigest: String?,
    )

    companion object {
        const val CHANNEL_ID = "expencircle_tx_detection"
        const val CHANNEL_NAME = "Transaction Detection"

        internal fun isBusinessSender(sender: String): Boolean {
            val trimmed = sender.trim()
            if (trimmed.none { it.isLetter() }) return false
            // Indian DLT business headers are typically 4-9 alphanumerics (e.g. HDFCBK, SBICARD, VM-SBICARD-S).
            return Regex("(?i)^(?:[a-z]{2}-)?[a-z0-9]{4,9}(?:-[a-z])?$").matches(trimmed)
        }

        internal fun stripBankSafetyFooter(message: String): String {
            var cleaned = message.replace("₹", "INR ")
            if (Regex(
                    """\bspent\s+on\s+(?:your\s+)?SBI\s+(?:Credit\s+)?Card(?:\s+(?:ending(?:\s+with)?|no\.?))?\s+(?:[xX*]+)?\d{4}\b""",
                    RegexOption.IGNORE_CASE
                ).containsMatchIn(cleaned)
            ) {
                cleaned = Regex(
                    """Safe\s+Banking\s+Tip:\s*Never\s+share\s+your\s+Card\s+Number,\s*CVV,\s*PIN,\s*OTP(?:,\s*Internet\s+Banking\s+User\s+ID)?,\s*Password,?\s*or\s+URN\s+with\s+anyone,\s*even\s+if\s+the\s+caller\s+claims\s+to\s+be\s+a\s+bank\s+employee\.?""",
                    RegexOption.IGNORE_CASE
                ).replaceFirst(cleaned, " ")
            }
            return cleaned
        }

        internal fun parseTransactionMessage(messageBody: String, sender: String): ParsedSmsData? {
            if (messageBody.isBlank()) return null
            val cleanedBody = stripBankSafetyFooter(messageBody)
            val lowerMsg = cleanedBody.lowercase()
            if (Regex("""\b(failed|pending|declined|unsuccessful|scheduled)\b|will be debited""").containsMatchIn(lowerMsg)) return null
            if (!Regex("""\b(upi|bank|acct|account|card|imps|neft|vpa|atm|a/c|rtgs|wallet)\b""").containsMatchIn(lowerMsg)) return null

            // 0. Exclude OTP / 2FA messages (Issue #12)
            val otpKeywords = listOf("otp", "verification code", "security code", "auth code", "secret code", "do not share", "never share", "valid for", "is your code")
            if (otpKeywords.any { lowerMsg.contains(it) }) {
                return null
            }

            // 0.1 Exclude Promotional / Marketing messages (Issue #13)
            val promoKeywords = listOf("flat rs", "flat inr", "cashback", "off on", "discount", "coupon", "pre-approved", "loan", "win cash", "hurry", "apply now", "promocode")
            if (promoKeywords.any { lowerMsg.contains(it) }) {
                return null
            }

            var amount: Double? = null

            // 1. Extract amount using priority regex avoiding balance collision (Issue #11)
            val verbAmountPattern = Pattern.compile(
                "(?:debited|credited|spent|paid|withdrawn|deposited|sent|received|txn\\s*rs|charged)\\s*(?:by|with|for|in|of|to)?\\s*(?:Rs\\.?|INR)?\\s*([0-9,]+(?:\\.[0-9]{1,2})?)",
                Pattern.CASE_INSENSITIVE
            )
            val vMatcher = verbAmountPattern.matcher(cleanedBody)
            if (vMatcher.find()) {
                amount = vMatcher.group(1)?.replace(",", "")?.toDoubleOrNull()
            }

            if (amount == null) {
                val amountVerbPattern = Pattern.compile(
                    "(?:Rs\\.?|INR)\\s*([0-9,]+(?:\\.[0-9]{1,2})?)\\s*(?:debited|credited|spent|paid|transferred|deposited|withdrawn)",
                    Pattern.CASE_INSENSITIVE
                )
                val avMatcher = amountVerbPattern.matcher(cleanedBody)
                if (avMatcher.find()) {
                    amount = avMatcher.group(1)?.replace(",", "")?.toDoubleOrNull()
                }
            }

            if (amount == null) {
                val amountPattern = Pattern.compile(
                    "(?:Rs\\.?|INR)\\s*([0-9,]+(?:\\.[0-9]{1,2})?)",
                    Pattern.CASE_INSENSITIVE
                )
                val matcher = amountPattern.matcher(cleanedBody)
                while (matcher.find()) {
                    val start = matcher.start()
                    val prefix = cleanedBody.substring(if (start > 20) start - 20 else 0, start).lowercase()
                    if (!prefix.contains("bal") && !prefix.contains("avl") && !prefix.contains("available") && !prefix.contains("limit")) {
                        amount = matcher.group(1)?.replace(",", "")?.toDoubleOrNull()
                        if (amount != null && amount > 0) break
                    }
                }
            }

            if (amount == null || amount <= 0) return null

            // 2. Determine transaction type (Credit/Income vs Debit/Expense)
            val hasDebitVerbs = lowerMsg.contains("debited") || lowerMsg.contains("sent rs") ||
                                lowerMsg.contains("sent inr") || lowerMsg.contains("txn rs") ||
                                lowerMsg.contains("spent") || lowerMsg.contains("paid") ||
                                lowerMsg.contains("withdrawn") || lowerMsg.contains("charged") ||
                                lowerMsg.contains("purchase of")

            val hasCreditVerbs = lowerMsg.contains("credited") || lowerMsg.contains("deposited") ||
                                 lowerMsg.contains("received") || lowerMsg.contains("cashback") ||
                                 lowerMsg.contains("refund") || lowerMsg.contains("salary") ||
                                 lowerMsg.contains("reversal") || lowerMsg.contains("added to")

            val isCredit: Boolean

            if (hasDebitVerbs && hasCreditVerbs) {
                if (lowerMsg.contains("debited from") || lowerMsg.contains("debited for") || lowerMsg.contains("debited by")) {
                    isCredit = false
                } else if (lowerMsg.contains("credited to") || lowerMsg.contains("credited with") || lowerMsg.contains("credited by")) {
                    isCredit = true
                } else {
                    isCredit = false
                }
            } else if (hasCreditVerbs) {
                isCredit = true
            } else if (hasDebitVerbs) {
                isCredit = false
            } else {
                val isBankTxn = lowerMsg.contains("a/c") || lowerMsg.contains("bank") ||
                                lowerMsg.contains("inr") || lowerMsg.contains("avl bal")
                if (!isBankTxn) return null

                isCredit = lowerMsg.contains("cr") || lowerMsg.contains("deposit")
            }

            val txType = if (isCredit) "income" else "expense"

            // 3. Smart payment method detection
            var paymentMethod = "UPI"
            if (lowerMsg.contains("credit card") || lowerMsg.contains("card") || lowerMsg.contains("cc ")) {
                paymentMethod = "Card"
            } else if (lowerMsg.contains("debit card") || lowerMsg.contains("dc ")) {
                paymentMethod = "Card"
            } else if (lowerMsg.contains("netbanking") || lowerMsg.contains("a/c") || lowerMsg.contains("deposited") || lowerMsg.contains("transfer") || lowerMsg.contains("trf")) {
                paymentMethod = "Transfer"
            } else if (lowerMsg.contains("cash")) {
                paymentMethod = "Cash"
            }

            // 4. Smart merchant / comment extraction
            var comment = if (isCredit) "Income / Deposit" else "Bank SMS from $sender"
            if (lowerMsg.contains("salary")) {
                val salaryPattern = Pattern.compile("(?:for|from)\\s+([A-Za-z0-9@\\.\\-_\\s&]+?)(?:\\s*-\\s*Salary|\\s*\\.|\\s+on|\\s+ref|\\s+avl|$)", Pattern.CASE_INSENSITIVE)
                val sMatcher = salaryPattern.matcher(cleanedBody)
                if (sMatcher.find()) {
                    var comp = sMatcher.group(1)?.replace(Regex("^[A-Z0-9]+ - "), "")?.trim() ?: ""
                    if (comp.isNotEmpty()) {
                        if (comp.length > 35) comp = comp.substring(0, 35).trim()
                        comment = "$comp - Salary"
                    } else {
                        comment = "Salary Deposit"
                    }
                } else {
                    comment = "Salary Deposit"
                }
            } else if (lowerMsg.contains("refund")) {
                comment = "Refund Received"
            } else if (lowerMsg.contains("cashback")) {
                comment = "Cashback Received"
            } else {
                val merchantPattern = Pattern.compile("(?:at|to|for|from|info)\\s+(?!inform\\s+you\\b)([A-Za-z0-9@\\.\\-_\\s&]{3,35})(?:\\s+on|\\s+ref|\\s+by|\\s+avl|\\.|$)", Pattern.CASE_INSENSITIVE)
                val mMatcher = merchantPattern.matcher(cleanedBody)
                if (mMatcher.find()) {
                    val mName = mMatcher.group(1)?.trim()
                    if (!mName.isNullOrEmpty()) {
                        comment = mName
                    }
                }
            }

            // 5. Smart initial category guess
            val suggestedCategory = if (isCredit) {
                if (lowerMsg.contains("salary") || lowerMsg.contains("payroll") || lowerMsg.contains("stipend")) {
                    "Salary"
                } else if (lowerMsg.contains("refund") || lowerMsg.contains("cashback") || lowerMsg.contains("reversal")) {
                    "Refund / Cashback"
                } else if (lowerMsg.contains("dividend") || lowerMsg.contains("interest") || lowerMsg.contains("mutual fund") || lowerMsg.contains("zerodha") || lowerMsg.contains("groww") || lowerMsg.contains("invest") || lowerMsg.contains("stock") || lowerMsg.contains("profit")) {
                    "Investments"
                } else if (lowerMsg.contains("rent") || lowerMsg.contains("tenant")) {
                    "Rental Income"
                } else if (lowerMsg.contains("freelance") || lowerMsg.contains("consulting") || lowerMsg.contains("client") || lowerMsg.contains("upwork") || lowerMsg.contains("fiverr")) {
                    "Freelance"
                } else if (lowerMsg.contains("gift") || lowerMsg.contains("reward") || lowerMsg.contains("prize")) {
                    "Gifts"
                } else {
                    "Other Income"
                }
            } else {
                val categoryText = "$comment $lowerMsg".lowercase()
                if (categoryText.contains("swiggy") || categoryText.contains("zomato") || categoryText.contains("restaurant") || categoryText.contains("food") || categoryText.contains("cafe") || categoryText.contains("dining")) {
                    "Food & Dining"
                } else if (categoryText.contains("amazon") || categoryText.contains("flipkart") || categoryText.contains("blinkit") || categoryText.contains("zepto") || categoryText.contains("instamart") || categoryText.contains("bigbasket") || categoryText.contains("dmart") || categoryText.contains("grofers") || categoryText.contains("myntra") || categoryText.contains("shopping") || categoryText.contains("mart")) {
                    "Shopping"
                } else if (categoryText.contains("uber") || categoryText.contains("ola") || categoryText.contains("fuel") || categoryText.contains("petrol")) {
                    "Transport"
                } else if (categoryText.contains("hospital") || categoryText.contains("pharmacy") || categoryText.contains("med")) {
                    "Health & Wellness"
                } else if (categoryText.contains("mutual fund") || categoryText.contains("zerodha") || categoryText.contains("groww") || categoryText.contains("invest")) {
                    "Investment"
                } else if (categoryText.contains("bill") || categoryText.contains("recharge") || categoryText.contains("electricity")) {
                    "Bills & Utilities"
                } else {
                    "General"
                }
            }

            val referenceDigest = Regex("""(?i)\b(?:utr|rrn|ref(?:erence)?|upi)[\s.:/#-]*(?:no|number|id)?[\s.:/#-]*([0-9]{12})\b""")
                .find(cleanedBody)?.groupValues?.get(1)?.let { ref ->
                    java.security.MessageDigest.getInstance("SHA-256")
                        .digest(ref.toByteArray()).joinToString("") { "%02x".format(it) }
                }

            return ParsedSmsData(
                amount = amount,
                isCredit = isCredit,
                txType = txType,
                paymentMethod = paymentMethod,
                comment = comment,
                suggestedCategory = suggestedCategory,
                referenceDigest = referenceDigest,
            )
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Telephony.Sms.Intents.SMS_RECEIVED_ACTION) {
            val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
            val sender = messages.firstOrNull()?.displayOriginatingAddress ?: return
            // Indian business sender IDs. Ignore person-to-person numbers before parsing.
            if (!isBusinessSender(sender) || messages.any { it.displayOriginatingAddress != sender }) return
            val body = messages.joinToString("") { it.displayMessageBody.orEmpty() }
            parseAndProcessTransaction(context, body, sender)
        }
    }

    private fun parseAndProcessTransaction(context: Context, messageBody: String, sender: String) {
        val parsed = parseTransactionMessage(messageBody, sender) ?: return
        val amount = parsed.amount
        val isCredit = parsed.isCredit
        val txType = parsed.txType
        val paymentMethod = parsed.paymentMethod
        val comment = parsed.comment
        val referenceDigest = parsed.referenceDigest

        // 6. IMMEDIATELY auto-log into Database with proper transaction type
        val dbHelper = DatabaseHelper(context)
        val categories = if (txType == "income") dbHelper.getIncomeCategories() else dbHelper.getCategories()
        val suggestedCategory = dbHelper.categoryLabel(parsed.suggestedCategory, categories, txType)
        val expenseDate = System.currentTimeMillis()
        val expenseId = dbHelper.insertExpense(amount, suggestedCategory, paymentMethod, comment, expenseDate, txType,
            sms = true, reference = referenceDigest)
        if (expenseId == -2L) return
        if (expenseId != -1L) {
            ExpenseWidgetProvider.sendUpdateBroadcast(context)
        }

        val notificationId = (System.currentTimeMillis() % 100000).toInt()

        // 7. Intent to EDIT the auto-logged expense
        val editIntent = Intent(context, SmsEditActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("EXTRA_EXPENSE_ID", expenseId)
            putExtra("EXTRA_SMS_EXPENSE_DATE", expenseDate)
            putExtra("EXTRA_IS_EDIT_MODE", true)
            putExtra("EXTRA_IS_AUTO_DETECTED", true)
            putExtra("EXTRA_TYPE", txType)
            putExtra("EXTRA_AMOUNT", amount)
            putExtra("EXTRA_CATEGORY", suggestedCategory)
            putExtra("EXTRA_PAYMENT_METHOD", paymentMethod)
            putExtra("EXTRA_COMMENT", comment)
            putExtra("EXTRA_NOTIFICATION_ID", notificationId)
        }

        val editPendingIntent = PendingIntent.getActivity(
            context,
            notificationId,
            editIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // 8. Intent to DISCARD (Delete) the auto-logged expense
        val discardIntent = Intent(context, NotificationDismissReceiver::class.java).apply {
            putExtra("EXTRA_EXPENSE_ID", expenseId)
            putExtra("EXTRA_SMS_EXPENSE_DATE", expenseDate)
            putExtra("FROM_SMS", true)
            referenceDigest?.let { putExtra("REF_DIGEST", it) }
            putExtra("EXTRA_NOTIFICATION_ID", notificationId)
        }
        val discardPendingIntent = PendingIntent.getBroadcast(
            context,
            notificationId + 1,
            discardIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // 9. Create Notification Channel
        createNotificationChannel(context)

        // 10. Show Notification with Edit & Discard actions
        val formattedAmount = if (amount % 1.0 == 0.0) amount.toInt().toString() else String.format(Locale.US, "%.2f", amount)
        val notifTitle = if (isCredit) "₹$formattedAmount Credited via $paymentMethod" else "₹$formattedAmount Spent via $paymentMethod"
        val bigText = if (isCredit) {
            "Credited ₹$formattedAmount in $suggestedCategory for $comment ($paymentMethod).\nTap to edit details, or tap Discard to delete."
        } else {
            "Logged ₹$formattedAmount in $suggestedCategory for $comment ($paymentMethod).\nTap to edit details, or tap Discard to delete."
        }

        val notifBuilder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(notifTitle)
            .setContentText("$comment · $suggestedCategory ($paymentMethod)")
            .setStyle(NotificationCompat.BigTextStyle().bigText(bigText))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_EVENT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(editPendingIntent)
            .setAutoCancel(true)
            .addAction(android.R.drawable.ic_menu_edit, "Edit", editPendingIntent)
            .addAction(android.R.drawable.ic_menu_delete, "Discard", discardPendingIntent)
            .setDefaults(NotificationCompat.DEFAULT_ALL)

        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        notificationManager?.notify(notificationId, notifBuilder.build())

        // Notify running Flutter app if in foreground
        MainActivity.notifyTransactionDetected(amount, suggestedCategory, paymentMethod, comment, txType)
    }

    private fun createNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Notifies when a new bank or UPI transaction SMS is detected and logged"
                enableVibration(true)
                enableLights(true)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            }
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.createNotificationChannel(channel)
        }
    }
}
