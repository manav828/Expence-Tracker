package com.manav.expense.expense_tracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class DailyCheckInTimeTest {
    private fun time(zone: String, year: Int, month: Int, day: Int, hour: Int, minute: Int) = Calendar.getInstance(TimeZone.getTimeZone(zone)).apply {
        clear(); set(year, month - 1, day, hour, minute)
    }
    @Test fun beforeEveningUsesToday() {
        val now = time("Asia/Kolkata", 2026, 12, 4, 18, 0)
        val next = DailyCheckInReceiver.nextTime(now, 19, 30)
        assertEquals(4, next.get(Calendar.DAY_OF_MONTH))
        assertEquals(19, next.get(Calendar.HOUR_OF_DAY))
        assertEquals(30, next.get(Calendar.MINUTE))
        assertTrue(next.after(now))
    }
    @Test fun afterEveningRollsIntoNextYear() {
        val next = DailyCheckInReceiver.nextTime(time("Asia/Kolkata", 2026, 12, 31, 20, 0), 19, 30)
        assertEquals(2027, next.get(Calendar.YEAR))
        assertEquals(Calendar.JANUARY, next.get(Calendar.MONTH))
        assertEquals(1, next.get(Calendar.DAY_OF_MONTH))
    }
    @Test fun daylightSavingsPreservesLocalHourInsteadOfAdding24Hours() {
        val now = time("America/New_York", 2026, 3, 7, 20, 0)
        val next = DailyCheckInReceiver.nextTime(now, 19, 30)
        assertEquals(8, next.get(Calendar.DAY_OF_MONTH))
        assertEquals(19, next.get(Calendar.HOUR_OF_DAY))
        assertEquals(30, next.get(Calendar.MINUTE))
        assertEquals(22 * 60 + 30, ((next.timeInMillis - now.timeInMillis) / 60000).toInt())
    }
}
