# ExpenCircle Android usage analytics

Firebase project `expencircle` receives events from the Android Play package `com.manav.expense.expense_tracker`. The separate local test package is not registered. Keep test builds free of production Firebase resources. The iOS collection flag is deactivated.

## Measurement limits

Profile & Settings > Share app usage is off initially. Opt-in applies across accounts on this installation. Turning it off stops future measurement and requests a local Analytics reset. It does not erase older server reports.

Only consenting installations contribute. A new measured installation is not necessarily a new ExpenCircle account. Reinstalling or resetting identifiers can change user counts. Standard Firebase reports cover active users, retention, new and returning usage, devices and versions. Standard automatic collection can include purchase metadata. The SDK handles installation identifiers. No custom user ID is set.

| Signal | Interpretation |
| --- | --- |
| screen_view | Fixed names for Home, Analytics and its tabs, Plan and its tabs, Split, Settings, Search, Membership and Gmail settings. |
| expense_created | One per successful manual expense in the single or multiple entry forms. Edits, income and automatic imports are excluded. |
| budget_saved | A category budget was saved. |
| split_group_created, split_group_joined, split_saved | A group was created or joined, or a split was saved, including edits. |
| gmail_connected, gmail_connection_failed | Result of a requested connection scan. Cancelling before the scan and background checks do not count. |
| membership_activated | Google Play purchase flow with active backend verification. Restore is excluded. This is a conversion signal, not an accounting record. |

## Closed-test verification

1. Review the privacy disclosure and Play Data safety answers before release. Keep advertising consent separate. Confirm developer traffic filtering in the linked Analytics property before using DebugView if test events must stay out of reports or exports. Debug mode alone does not guarantee exclusion.
2. Install the updated Play-signed build from the designated testing track. Do not uninstall a personal ledger to sideload an upload-key build.
3. On an authorized test device run `adb shell setprop debug.firebase.analytics.app com.manav.expense.expense_tracker` and restart ExpenCircle. Open Firebase > Analytics > DebugView. Use an installation that has never opted in. Check that opening screens and choosing Keep off produce no new events from that device.
4. In Profile & Settings enable Share app usage and confirm Allow analytics. Open each main tab, then switch between Overview, Transactions and Calendar. Check for screen_view with only fixed screen names and SDK metadata.
5. Use synthetic test records and a test mailbox. Check the actions in the table. Do not make a real purchase to test conversion. Use a Play license tester. Check that custom events contain no financial parameters, user IDs, group names, invite codes, email addresses, tokens, message data, URLs, notes, or error strings.
6. Switch usage sharing off. Restart the app, repeat navigation and verify no new app events. Disable debugging with `adb shell setprop debug.firebase.analytics.app .none.` and restart.
7. To report the membership funnel, use the membership screen followed by membership_activated. Mark the event as a key event only if desired. Avoid adding automatic purchase counts to this signal.

[Firebase DebugView](https://firebase.google.com/docs/analytics/debugview) · [Consent settings](https://developers.google.com/tag-platform/security/guides/app-consent) · [Automatically collected events](https://support.google.com/analytics/answer/9234069)
