# Evening expense check-in

Settings → Evening check-in provides an optional phone-only reminder. It starts
off; enabling it asks for notification permission and defaults to 7:30 PM in the
device's local time zone. The user can change the time or turn it off.

The notification says “Anything left to log today?” because the app cannot infer
transactions the user has never entered. It does not incorrectly treat an
existing entry as proof that the whole day is complete. No amounts, names or
transaction details appear on the lock screen. A tap opens the existing multi-entry
form. Foreground reminders are suppressed to avoid interrupting someone using
the app. There is no repeating nag or catch-up burst.

Scheduling is local: Android AlarmManager plus a single receiver; iOS
UNCalendarNotificationTrigger. No new runtime package, server job or Supabase
migration is required. Preferences belong to the active account on the device;
switching accounts or signing out replaces/cancels the native schedule.

Android restores its schedule after reboot, app updates or local clock/time-zone changes.
The window is approximate, without an exact-alarm permission. Alarms delayed
more than an hour are skipped instead of sending an unwanted late-night nudge.
iOS and Android notification controls, Focus and battery settings can affect
delivery. Disabling the reminder also removes its delivered notification.

References: [Android inexact alarms](https://developer.android.com/develop/background-work/services/alarms),
[Apple notification guidance](https://developer.apple.com/design/human-interface-guidelines/notifications),
[Apple typography](https://developer.apple.com/design/human-interface-guidelines/typography).
