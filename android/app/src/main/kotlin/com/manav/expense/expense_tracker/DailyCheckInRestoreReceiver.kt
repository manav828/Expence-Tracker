package com.manav.expense.expense_tracker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class DailyCheckInRestoreReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_MY_PACKAGE_REPLACED)) {
            DailyCheckInReceiver.schedule(context)
        }
    }
}
