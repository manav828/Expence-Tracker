package com.manav.expense.expense_tracker

import android.Manifest
import android.accounts.Account
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.Scope
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val WIDGET_CHANNEL = "com.manav.expense/widget"
    private val PERMISSION_CHANNEL = "com.manav.expense/permissions"
    private val PUSH_CHANNEL = "com.manav.expense/push_notifications"
    private val PUSH_CHANNEL_ID = "expencircle_push_reminders"
    private val SMS_PERMISSION_REQUEST_CODE = 2001
    private var dailyCheckInChannel: MethodChannel? = null

    companion object {
        private const val TX_CHANNEL = "com.manav.expense/transaction_detection"
        var transactionChannel: MethodChannel? = null

        fun notifyTransactionDetected(amount: Double, category: String, paymentMethod: String, comment: String, type: String = "expense") {
            val data = mapOf(
                "amount" to amount,
                "category" to category,
                "paymentMethod" to paymentMethod,
                "comment" to comment,
                "type" to type,
                "isExpense" to (type == "expense")
            )
            transactionChannel?.invokeMethod("onTransactionDetected", data)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Note: Do NOT request sensitive permissions (SMS/Notifications) on cold start.
        // Google Play Store policy requires in-app prominent disclosure before requesting SMS.
        // Permissions are requested on-demand through Flutter when the user enables SMS tracking.
    }

    private fun requestRequiredPermissionsIfNeeded() {
        val permissionsToRequest = mutableListOf<String>()

        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS) != PackageManager.PERMISSION_GRANTED) {
            permissionsToRequest.add(Manifest.permission.RECEIVE_SMS)
        }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) {
            permissionsToRequest.add(Manifest.permission.READ_SMS)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                permissionsToRequest.add(Manifest.permission.POST_NOTIFICATIONS)
            }
        }

        if (permissionsToRequest.isNotEmpty()) {
            ActivityCompat.requestPermissions(this, permissionsToRequest.toTypedArray(), SMS_PERMISSION_REQUEST_CODE)
        }
    }

    private var gmailReply: MethodChannel.Result? = null
    private val gmailRequest = 8134

    private fun authorizeGmail(email: String, interactive: Boolean, reply: MethodChannel.Result) {
        if (gmailReply != null) {
            reply.error("busy", "Authorization already in progress", null)
            return
        }
        gmailReply = reply
        val request = AuthorizationRequest.builder()
            .setAccount(Account(email, "com.google"))
            .setRequestedScopes(listOf(Scope("https://www.googleapis.com/auth/gmail.readonly")))
            .build()
        Identity.getAuthorizationClient(this).authorize(request)
            .addOnSuccessListener { result ->
                val pending = result.pendingIntent
                if (pending != null && interactive) {
                    try {
                        startIntentSenderForResult(pending.intentSender, gmailRequest, null, 0, 0, 0)
                    } catch (_: Exception) {
                        finishGmail(null)
                    }
                } else {
                    finishGmail(result.accessToken)
                }
            }.addOnFailureListener { finishGmail(null) }
    }

    private fun finishGmail(token: String?) {
        gmailReply?.success(token)
        gmailReply = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != gmailRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val token = runCatching {
            Identity.getAuthorizationClient(this).getAuthorizationResultFromIntent(data).accessToken
        }.getOrNull()
        finishGmail(token)
    }

    private fun triggerVibration(durationMs: Long): Boolean {
        val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            manager?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
        if (vibrator == null || !vibrator.hasVibrator()) return false
        return runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(
                    VibrationEffect.createOneShot(durationMs, VibrationEffect.DEFAULT_AMPLITUDE)
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(durationMs)
            }
            true
        }.getOrDefault(false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "expencircle/haptics")
            .setMethodCallHandler { call, reply ->
                if (call.method == "vibrate") {
                    val requestedMs = (call.argument<Number>("durationMs")?.toLong() ?: 30L)
                        .coerceIn(10L, 120L)
                    reply.success(triggerVibration(requestedMs))
                } else {
                    reply.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "expencircle/gmail")
            .setMethodCallHandler { call, reply ->
                if (call.method == "authorize") {
                    authorizeGmail(call.argument<String>("email")!!, call.argument<Boolean>("interactive") == true, reply)
                } else {
                    reply.notImplemented()
                }
            }

        dailyCheckInChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.manav.expense/daily_check_in").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "configure" -> {
                        try {
                            DailyCheckInReceiver.configure(this, call.argument<Boolean>("enabled") == true, call.argument<Int>("hour") ?: 19, call.argument<Int>("minute") ?: 30)
                            result.success(null)
                        } catch (_: Exception) { result.error("schedule_failed", "Could not schedule the check-in.", null) }
                    }
                    "consumeLaunch" -> {
                        val launch = intent?.getBooleanExtra("DAILY_CHECK_IN", false) == true
                        intent?.removeExtra("DAILY_CHECK_IN")
                        result.success(launch)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "updateWidget") {
                ExpenseWidgetProvider.sendUpdateBroadcast(this)
                result.success(true)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSION_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasSmsPermission" -> {
                    val hasReceive = ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED
                    val hasRead = ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED
                    result.success(hasReceive && hasRead)
                }
                "requestSmsPermission" -> {
                    requestRequiredPermissionsIfNeeded()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        val txChan = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TX_CHANNEL)
        transactionChannel = txChan
        txChan.setMethodCallHandler { call, result ->
            if (call.method == "takeSmsEdit") {
                val id = intent.getLongExtra("EXTRA_EXPENSE_ID", -1L)
                val date = intent.getLongExtra("EXTRA_SMS_EXPENSE_DATE", -1L)
                if (id > 0 && date > 0) {
                    intent.removeExtra("EXTRA_SMS_EXPENSE_DATE")
                    val notificationId = intent.getIntExtra("EXTRA_NOTIFICATION_ID", -1)
                    if (notificationId >= 0) getSystemService(NotificationManager::class.java).cancel(notificationId)
                    result.success(mapOf("id" to id, "date" to date))
                } else {
                    result.success(null)
                }
            } else {
                result.notImplemented()
            }
        }

        ensurePushNotificationChannel()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PUSH_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "showForegroundNotification") {
                val title = call.argument<String>("title") ?: "Payment Reminder"
                val body = call.argument<String>("body") ?: "You have a new payment reminder."
                showPushNotification(title, body)
                result.success(true)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun ensurePushNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                PUSH_CHANNEL_ID,
                "Settlement Reminders",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Payment and settlement reminders from split group members"
                enableVibration(true)
                enableLights(true)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.createNotificationChannel(channel)
        }
    }

    private fun showPushNotification(title: String, body: String) {
        ensurePushNotificationChannel()
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val notificationId = (System.currentTimeMillis() % 100000).toInt()
        val pendingIntent = PendingIntent.getActivity(
            this,
            notificationId,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = NotificationCompat.Builder(this, PUSH_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)

        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        manager?.notify(notificationId, builder.build())
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.hasExtra("EXTRA_SMS_EXPENSE_DATE")) {
            transactionChannel?.invokeMethod("onSmsEdit", null)
        }
        if (intent.getBooleanExtra("DAILY_CHECK_IN", false)) {
            dailyCheckInChannel?.invokeMethod("openEntry", null)
            intent.removeExtra("DAILY_CHECK_IN")
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        super.cleanUpFlutterEngine(flutterEngine)
        transactionChannel = null
        dailyCheckInChannel?.setMethodCallHandler(null)
        dailyCheckInChannel = null
    }
}
