# ExpenCircle · Google Play release

Candidate 1.0.5+6 · Android 36 · com.manav.expense.expense_tracker

## Before uploading any bundle

1. Verify the developer account in [Play Console](https://play.google.com/console/), create a free Finance app and select India for this first rollout. Check the permanent package name, version code and any existing upload certificate before uploading.
2. Back up ~/.expencircle/upload.jks and android/key.properties in encrypted private storage. Never commit them. Export any unsynced data before removing an older debug-signed installation. Play signing may require a fresh install.
3. Use Play App Signing. For continued Shorebird support build the final bundle with shorebird release android, then upload its AAB to Internal testing. A normal flutter build appbundle --release does not include Shorebird updates. Increase the build number after each Play upload.
4. In Play Console → App integrity, copy the **app signing** SHA-1 into a Google Android OAuth client matching the package in the login project. Add SHA-1 and SHA-256 to Firebase. Add the Play SHA-256 to web/.well-known/assetlinks.json, remove development fingerprints from production and deploy. Check Google login, Gmail authorization and invitation links from the Play installation.

## Subscriptions and server

1. Activate the following auto-renewing subscriptions in Play Console. Use **standard** as the base plan ID for each, India and INR only. Prices below are suggested starting values. The Android display uses Play prices. Web pricing changes do not update Play.

| Product ID | Period | INR | Additional members |
|---|---|---:|---:|
|personal_monthly|Monthly|59|0|
|personal_yearly|Yearly|399|0|
|family_yearly_1|Yearly|748|1|
|family_yearly_2|Yearly|1097|2|
|family_yearly_3|Yearly|1446|3|
|family_yearly_4|Yearly|1795|4|

2. Enable Google Play Android Developer API in Google Cloud. Create a dedicated service account. Invite its email under Play Console → Users and permissions with app access, financial data/orders and manage orders & subscriptions permissions. Store its JSON as **PLAY_SERVICE_ACCOUNT_JSON** in Supabase Edge Function secrets only. Never put it in Flutter or Git.
3. Apply supabase/migrations/20261213000100_play_membership.sql after existing migrations. From the linked project root run supabase functions deploy play-membership and supabase functions deploy console-billing. Keep JWT verification enabled for play-membership.
4. In Supabase Cron schedule a POST to the deployed play-membership function every five minutes with body {} and Authorization Bearer using the project's service_role JWT from Vault. Restrict access to the scheduler. A user JWT will only verify a single submitted token. Check logs for HTTP 200 and zero failures. Each batch handles 50 oldest due records. Monitor lag and API quotas before scaling. Process Google refunds in Play Console. Reconcile sales against Play financial reports, excluding license tests. Test purchases can appear in the admin order totals.
5. Add license testers and internal testers. Install from the Play opt-in link. Test approval, decline, pending purchase, offline retry, restore after reinstall, wrong account, cancellation, expiry, grace, hold, refund, renewal with Family members, duplicate callbacks and web access. Confirm acknowledgment in Play and correct seat count. Do not launch paid access until these pass.

## Review and privacy

- Deploy web changes. Verify /delete-account and /privacy-policy on www.expencircle.com without login. Confirm the exact privacy URL in the deployment. Test Profile → Delete account. Support must verify ownership and manually erase linked data, including cloud records and uploads, and explain any required retention. Remind users to cancel subscriptions separately.
- Complete Google OAuth brand and restricted Gmail read-only verification, including the consent and data-use video. Check the actual OAuth project used by the release app. Never use real customer mail in recordings.
- Declare RECEIVE_SMS under SMS-based money management with a demo of the permission disclosure, opt-in, bank message detection, denial and manual entry. Approval is required to retain this permission. Do not claim inbox history access. If rejected, remove SMS receiving from the Play build before resubmitting.
- Complete Data safety against actual data flows including personal and family financial data, Gmail and SMS derived transactions, authentication, receipts, analytics, advertising IDs and SDKs. Complete financial features declaration, ads, content rating, target audience, app access with dedicated reviewer credentials and instructions. Check AdMob test devices and consent requirements. Supply a 512×512 icon, 1024×500 feature graphic and current phone screenshots.
- Review pre-launch reports on 16 KB devices. Exercise notifications, receipts, deep links, cloud recovery, Family privacy and account deletion. If required for a new personal developer account, run closed testing with at least 12 testers opted in continuously for 14 days and apply for production access.
- See [Play billing](https://developer.android.com/google/play/billing/integrate), [SMS policy](https://support.google.com/googleplay/android-developer/answer/10208820) and [testing requirements](https://support.google.com/googleplay/android-developer/answer/14151465).

