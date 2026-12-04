package com.manav.expense.expense_tracker

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.util.Calendar

/** One device-local, inexact alarm; never uses an exact-alarm permission. */
class DailyCheckInReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION) return
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.getBoolean("enabled", false)) return
        schedule(context)
        val now = Calendar.getInstance()
        val target = prefs.getInt("hour", 19) * 60 + prefs.getInt("minute", 30)
        val elapsed = (now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE) - target + 1440) % 1440
        // A delayed alarm must not wake someone hours after their chosen time.
        if (elapsed >= 60) return
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        if (manager.runningAppProcesses?.any { it.pid == android.os.Process.myPid() && it.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND } == true) return
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return
        val notifications = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications.createNotificationChannel(NotificationChannel(CHANNEL, "Evening check-in", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Your optional daily expense check-in"
                setSound(null, null)
                enableVibration(false)
            })
        }
        val open = Intent(context, MainActivity::class.java).apply {
            putExtra("DAILY_CHECK_IN", true)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val tap = PendingIntent.getActivity(context, ID, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_check_in)
            .setContentTitle("A moment for your money")
            .setContentText("Anything left to log today? Finish your expense log whenever you're ready.")
            .setStyle(NotificationCompat.BigTextStyle().bigText("Anything left to log today? Finish your expense log whenever you're ready."))
            .setContentIntent(tap).setAutoCancel(true).setSilent(true)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE).build()
        try { notifications.notify(ID, notification) } catch (_: SecurityException) { /* Permission was revoked. */ }
    }

    companion object {
        const val PREFS = "daily_check_in"
        const val ACTION = "com.manav.expense.DAILY_CHECK_IN"
        const val CHANNEL = "expencircle_evening_check_in"
        const val ID = 730019

        fun configure(context: Context, enabled: Boolean, hour: Int, minute: Int) {
            require(hour in 0..23 && minute in 0..59)
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putBoolean("enabled", enabled).putInt("hour", hour).putInt("minute", minute).commit()
            val notifications = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notifications.cancel(ID)
            schedule(context)
        }

        fun nextTime(now: Calendar, hour: Int, minute: Int): Calendar = (now.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, hour); set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            if (!after(now)) add(Calendar.DAY_OF_YEAR, 1)
        }

        fun schedule(context: Context) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val alarm = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, DailyCheckInReceiver::class.java).setAction(ACTION)
            val pending = PendingIntent.getBroadcast(context, ID, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            alarm.cancel(pending)
            if (!prefs.getBoolean("enabled", false)) return
            val target = nextTime(Calendar.getInstance(), prefs.getInt("hour", 19), prefs.getInt("minute", 30))
            alarm.setWindow(AlarmManager.RTC_WAKEUP, target.timeInMillis, 30 * 60 * 1000L, pending)
        }
    }
}
