# ExpenCircle — Google Play, Google Cloud, Firebase and Search Console

**Handoff updated 27 December 2026.** The last verified Play installation was 1.1.0 (11). The latest verified local bundle was 1.1.1 (12). Later update and review prompt code has no build yet. This record combines dated screenshots, developer reports, code and artifact checks. See the [master knowledge bank](../KNOWLEDGE.md) for the broader engineering history.

**Evidence labels** · **Observed** means a screenshot, local artifact or code confirms it. **Reported** means the operator said it was done. **Proposed** means we prepared an answer or recommended a setting. **Open** means the final state needs confirmation. Keep credentials, private review links and customer data out of this file.

## 1. Where we left off

| Workstream | Last known state | Next check |
|---|---|---|
| Play internal testing | **Historical** Build 7 was available to internal testers. | Use the closed track for the current tester group. Check active releases per track. |
| Play closed testing | **Observed** Alpha 1.0.3 (10) published for India. A subsequent phone check found Play-installed 1.1.0 (11). | Verify the latest track assignment and highest uploaded code before choosing another code. |
| Play production | **Open** No public launch or production access approval recorded. | Check Dashboard for testing eligibility and remaining tasks. |
| Gmail restricted scope | **Reported** The Cloud justification and demo link were updated and the developer replied to Google. **Open** Final decision. | Check Verification Centre and the original review email thread. |
| Billing | **Reported** service account invited, migration applied and play-membership deployed. | Confirm app permissions, live products, backend secrets and an end-to-end licence test. |
| SMS | **Observed** RECEIVE_SMS is present. A declaration was requested. | Check the submitted answers, demo and review decision. No approval recorded. |
| Firebase Analytics | **Observed** Empty dashboard before integration. Opt-in Android SDK included in local build 12. | Verify consent and delivery on a Play-installed release. See section 9. |
| Search Console | **Reported** December performance and indexing samples. **Observed** 62 guides in the live sitemap on 27 December. | Compare equivalent reporting windows. See section 10. |
| App updates | **Observed** [Admin editor](https://www.expencircle.com/admin/app-updates) deployed and merged into main. | Verify Play prompts with two eligible builds once a client containing the feature ships. See section 11. |

Play review, OAuth brand verification, Gmail restricted-scope approval and Play Billing authorisation are separate processes. A successful internal install proves none of the other approvals.

## 2. Identity and public URLs

| Item | Value |
|---|---|
| Public app | ExpenCircle · English (United Kingdom), en-GB |
| Android application ID | `com.manav.expense.expense_tracker` |
| Android build | min SDK 24, target and compile SDK 36 in the audited release |
| iOS bundle ID to verify | `com.manav.expense.expenseTracker` |
| Google Cloud OAuth project | [Expence tracker](https://console.cloud.google.com/auth/overview?project=expence-tracker-512608) · `expence-tracker-512608` · number `399080992633` |
| Firebase project | [ExpenCircle](https://console.firebase.google.com/project/expencircle/settings/general) · `expencircle` · number `205303469119` |
| Support | expencircle.help@gmail.com |
| Public pages | [Home](https://www.expencircle.com/) · [Gmail feature](https://www.expencircle.com/gmail) · [Privacy policy](https://www.expencircle.com/privacy-policy) · [Terms](https://www.expencircle.com/terms-of-service) · [Account deletion](https://www.expencircle.com/delete-account) |
| Store URL | [Play listing](https://play.google.com/store/apps/details?id=com.manav.expense.expense_tracker) · visibility depends on track and Google account |

The OAuth clients in [AppConfig](../lib/core/config/app_config.dart) and [iOS configuration](../ios/Runner/Info.plist) point to the 399080992633 project by default. Android Firebase configuration identifies 205303469119. These IDs explain the two project names seen during setup. Changing a display name does not move clients or change project IDs. Confirm build overrides and the client actually used before editing OAuth settings. No separate Gmail scope request for the Firebase project was established.

## 3. Play Console account, app and merchant setup

- **Observed** The developer account and ExpenCircle app were created. The operator considered a reusable developer brand for multiple apps. The final public developer name, legal identity, trader answer, address and phone were not established here. Use the verified account details. Do not infer trader status from a desire to keep contact details private.
- **Proposed** Finance category, free installation with paid Personal and Family features, India first. The closed-track country was confirmed as India. Other availability and the final app category need checking.
- **Reported** The merchant form used Computer software. Business name, statement descriptor, public contact details and payments verification status must be checked in the actual payments profile. Unchecking reuse of legal information still leaves required public fields.
- Play Billing was prepared for Android digital subscriptions. Razorpay was the operator's existing payment provider for web purchases. An in-app website redirect to avoid Play fees was discussed, not approved as a checkout strategy. Verify applicable [Play payments rules](https://support.google.com/googleplay/android-developer/answer/9858738) before changing the purchase flow.

### Store listing and review access

In [Play Console](https://play.google.com/console/), open ExpenCircle → Grow users → Store presence → Store listings → Default store listing. The listing screenshot showed ExpenCircle, en-GB and an 80-character short-description field. The exact submitted descriptions and icon file are unconfirmed.

- **Prepared** `store-assets/ExpenCircle-Play-512.png` uses the original wallet mark on opaque cream `#FFF8EE`. Replace the App icon under Graphics and check Publishing overview. No new bundle is required for a listing-only change. The Android launcher uses separate assets. The final uploaded icon is unconfirmed.
- Other assets include `store-assets/ExpenCircle-Feature-Graphic.png`, eight ordered screenshots in `store-assets/phone-screenshots/` and artwork in `screen/logos/`. Confirm the final selection and any applicable asset declarations.
- **Observed** Internal testers saw the package ID, “unreviewed” and a placeholder icon. Play displayed a temporary-listing notice. Check listing review status before diagnosing a launcher icon issue. See [testing guidance](https://support.google.com/googleplay/android-developer/answer/9845334).
- **Observed** App access was marked restricted. The review account was present in Supabase. **Reported** Family access was granted. Keep the reusable credentials in protected storage and the restricted Play sign-in fields only. Test fresh sign-in, Family access, skipping Gmail and SMS, and accessing the paid screens without purchase or owner intervention. The Play login does not provide a bank-linked Gmail inbox.
- Account deletion page previously returned HTTP 200 without sign-in. Profile & Settings → Delete account starts an email request. The user must send it. Support checks ownership and manually processes deletion, retention and cloud uploads. Subscription cancellation is separate. See [deletion process](../legal/delete-account.md).

### App content declarations

The following records the guidance prepared for the forms. Compare with the exact shipped bundle and saved console answers. A recommendation is not proof a checkbox was submitted.

| Form | Evidence and answer prepared |
|---|---|
| Privacy policy | Use the public privacy URL above. Check that it loads without login. |
| Sign-in details | Yes, restricted. Include the dedicated reviewer login and navigation instructions. |
| Ads | The Android app includes AdMob banner code in Analytics. Declare ads for the ad-supported version even if paid users do not see them. |
| Advertising ID | Yes. Build 10 contains AD_ID. The merger report identified Play Services Ads API 24.1.0, Ads Identifier 18.0.0 and Measurement SDK API 20.1.2. Proposed purposes were Advertising or marketing, Analytics, and Fraud prevention, security and compliance. No separate use for login, account management, developer messages or custom app content was found. [SDK disclosure](https://developers.google.com/admob/android/privacy/play-data-disclosure). |
| Content rating | Contact support address above. All other app types. No ratings-relevant bundled content identified. User sharing yes, primary user-generated content no. No public graphic content feed, chat or chat moderation found. General feedback and owner removal exist, dedicated user blocking and abuse reporting were not found. Family approval and shareable Split codes differ. Avoid claiming strict friends-only control if forwarded codes allow entry. Review [UGC policy](https://support.google.com/googleplay/android-developer/answer/9876937). |
| Purchases and audience | Digital subscriptions yes. No real-world location sharing, gambling or age-restricted sales identified in our review. Recheck the actual questionnaire. Final IARC rating, target ages, online content, financial features, health, government and trader declarations were not verified. |
| Data safety | Reconcile account identifiers, financial records, uploaded receipts/photos, group and household sharing, support content, SDK diagnostics and identifiers with actual handling. Check collection, sharing, optionality, purposes, retention and deletion separately. Local parsing and cloud sync are different data flows. No completed form export was inspected. [Google form guidance](https://support.google.com/googleplay/android-developer/answer/10787469). |

### Encryption and storage evidence

Build 9 introduced HTTPS validation for stored and new Google Sheets webhooks and prevents financial payloads from being replayed to redirects. The editor was not found in current Settings, but older saved settings can trigger automatic sync. Android release configuration explicitly disables cleartext traffic. Build 10 retained the network policy. See [Sheets service](../lib/services/google_sheets_service.dart), [transport tests](../test/google_sheets_transport_test.dart) and [Android policy](../android/app/src/release/res/xml/network_security_config.xml).

Supabase and Gmail use HTTPS. The R2 media function uses HTTPS and temporary signed URLs for private media. R2 credentials were reported rotated and backend secrets configured. A corrected public base URL was reported for public assets. Check private bucket access separately. Windows TLS checks on sampled Google and Supabase hosts succeeded. No exhaustive device traffic capture of the SDKs was completed. Do not use this record as a blanket transport certification.

## 4. Android releases and testing

| Release | What happened |
|---|---|
| 1.0.5+6 | Earlier local candidate in the old checklist. The first Play version name was reset to 1.0.0 while increasing the build code. |
| 1.0.0+7 | Internal track active and available to testers. |
| 1.0.1+8 | Signed and published to Shorebird. Play displayed a missing native debug symbols warning. No matching symbols archive was found. Retain matching release symbols for future crash diagnosis. |
| 1.0.2+9 | Signed local Shorebird dry run, encryption changes, 326 tests passed. Reported closed-test draft flagged RECEIVE_SMS. |
| 1.0.3+10 | Signed local Shorebird dry run, 326 tests passed. The later submission screenshot showed Published on 21 December 2026 at 11:56 pm for closed Alpha. |
| 1.1.0+11 | **Observed** Android package manager showed version 1.1.0, code 11, installed by `com.android.vending`. This establishes Play delivery to the checked phone. |
| 1.1.0+12 | **Historical local artifact** Older candidate using code 12. Do not select it for the 1.1.1 release. |
| 1.1.1+12 | **Observed locally** Signed closed-testing candidate with optional Firebase Analytics. All 615 checked bundle entries matched the build 11 upload certificate. **Open** Upload, approval and rollout. |

**Latest checked bundle** `build/app/outputs/bundle/release/ExpenCircle-v1.1.1-12-Closed-Testing.aab` (59,619,187 bytes). SHA-256 `0E4421AE4FF10D0C5B530BCA1A0F5D71122FE3E3004123D5E235C753ECC7189F`. This identifies the file, not the Play app-signing key. Check App bundle explorer across all tracks for prior use of 12. If already uploaded, choose an unused higher code.

The candidate included Analytics date filters, Family sync retries, budget and navigation changes, Split improvements and optional app usage analytics. The focused validation covered 138 automated tests. These results predate the Play update and review integrations. The Android build used Kotlin 2.3.21 and Android Gradle Plugin 8.13.2.

**Historical build 10** `build/ExpenCircle-1.0.3+10.aab` had SHA-256 `E51AFEB2AEC2657EA1FF70F71CDF0615071E8A5EA77426B16624C7E1A783A32A`.

Shorebird Flutter 3.29.0 was pinned after its newer default required a different Gradle version. The embedded release version came from command-line overrides. At review time `pubspec.yaml` still contained 1.0.5+6. Check every Play track and draft for used codes before choosing the next number. If 10 remains highest, 11 is the next candidate.

Historical build command, local validation only

```powershell
shorebird release android --flutter-version=3.29.0 --build-name 1.0.3 --build-number 10 --dry-run --no-confirm
```

Dry runs did not register releases 9 or 10 on Shorebird. Do not assume those Play installs can receive patches. Verify release registration and binary compatibility before planning an update. Manifest, permissions and native Kotlin changes need a new AAB. Never reuse an uploaded version code.

### Track operation

1. Internal testing → Testers → create or select the email list, save and copy the opt-in link. Testers must use the listed Google account. The link appears once the track is available. The store URL alone does not opt users in.
2. A sideloaded APK can conflict with Play signing. Verify cloud data and back up unsynced local records before considering uninstall. Test Google login on the Play-installed build. Delayed web Family history was reported separately.
3. Closed testing → Alpha → Testers. The screenshot showed **ExpenCircle Closed Testers**, India, resume track, country selection independent of production and full rollout of 1.0.3 (10) within Alpha. Use this track's own opt-in link. Internal testers switching tracks should leave the internal test first.
4. The initial 19-change review screen was superseded by a Published submission for Alpha on 21 December. This covered closed testing. Check Publishing overview and the production dashboard separately for later decisions.
5. For accounts subject to [Google's new personal account requirement](https://support.google.com/googleplay/android-developer/answer/14151465), maintain at least 12 closed testers continuously opted in for 14 days. We discussed recruiting 15–20 for a buffer. Invitations alone and internal installs do not establish eligibility. Collect feedback and apply for production access when Dashboard allows it.

Keep dated tester feedback, fixes and regression results. Release when changes are ready. A three-to-five-day cadence was a suggestion for closed testing, not a Google requirement.

## 5. Play signing and Google sign-in

**Observed issue** Google sign-in failed after installation through Play. A fingerprint was reportedly added, but there was confusion between classical and post-quantum certificates. The final working fingerprint and resolution were not independently established.

1. Open ExpenCircle → Test and release → App integrity or Protected with Play → Play app signing. Find the **app signing key certificate**. Distinguish it from the local upload key. Keep the upload key and `android/key.properties` backed up privately.
2. Compare the certificate of the actual installed Play APK with the fingerprints shown by Play. For multiple signing certificates, use the fingerprints applicable to the delivered builds. Do not rely on an old pasted SHA-1 or key label alone.
3. In [Google Auth Platform → Clients](https://console.cloud.google.com/auth/clients?project=expence-tracker-512608), verify the Android package and corresponding SHA-1 registrations. Preserve separate debug and upload registrations where needed. Check the Web client audience configured for Supabase and the iOS client and reversed URL scheme.
4. Review Firebase → Project settings → General → Android app fingerprints and the SHA-256 entries in `web/.well-known/assetlinks.json` for App Links. Check for cross-project client conflicts before adding duplicate registrations.
5. Test Google login first, Gmail consent separately, then invite links. A Supabase project host appearing in the sign-in flow does not identify the Gmail scope project.
6. The local Android package `com.manav.expense.expense_tracker.localtest` uses a separate Android OAuth client. Its package and certificate cannot establish access for the Play app. Preserve the Play installation and local ledger. The owner chose to keep the local test package out of Firebase Analytics.

## 6. SMS declaration for Play

**Recommended use case** SMS-based money management. RECEIVE_SMS supports automatic bank debit and income tracking for budgeting. We found no SMS-based payment authorisation, UPI initiation or bank authentication feature. Do not claim the separate financial-transactions exception or guaranteed financial-only sender access. No call-log use was found.

**Bundle evidence** The build 9 manifest contained RECEIVE_SMS and a receiver protected by BROADCAST_SMS for SMS_RECEIVED. It did not request READ_SMS, SEND_SMS, WRITE_SMS, MMS, WAP push or call-log permissions. Build 10 retained SMS detection. Check each new merged manifest.

**What happens** Android receives new messages. [SmsReceiver.kt](../android/app/src/main/kotlin/com/manav/expense/expense_tracker/SmsReceiver.kt) checks business-style sender formatting and multipart consistency, then reads matching bodies locally. It filters for financial terms and excludes common OTP, marketing and failed-transaction patterns. It estimates amount, direction, payment method, category and comment and immediately inserts the record into SQLite. The processing time is used. Notifications provide Edit and Discard. Reference digests and discard records help prevent duplicate Gmail imports.

**Consent** On Android the automatic illustrated SMS offer follows an explicit Gmail decline and is remembered per account on that device. Connecting Gmail suppresses the offer. Settings → Bank SMS access remains available. Enable bank SMS precedes the OS permission. Notifications have a separate permission. Existing SMS access is not automatically revoked by connecting Gmail. Revocation uses Android Settings.

**Limits** No whole-message upload path or SMS inbox query was found. Sender IDs, payee or salary text fragments may appear in ledger comments and sync or be shared. Sender format does not authenticate banks. False matches are possible. No account, active-plan or separate per-user enable check was found in the native receiver. Verify sign-out and account switching, lock-screen visibility and processing with notifications denied. Manual entry and Gmail remain alternatives, which makes Google's critical-core-functionality test a genuine review risk. Explain why live SMS-only capture cannot be replicated by email. Never repurpose SMS-derived records for targeted advertising.

**Proposed review instructions** (under 500 characters)

> ExpenCircle uses RECEIVE_SMS to track expenses and income from incoming bank alerts, including when the app is closed. Sign in, open Settings > Bank SMS access, review the disclosure and grant permission. Receive a supported bank transaction SMS. Review, edit or discard the automatic ledger entry. SMS parsing occurs on-device. Complete messages are not uploaded. Extracted transaction details may sync to the cloud or be shared with Family according to account settings.

**Video** The console described the field as optional, while [Google's declaration instructions](https://support.google.com/googleplay/android-developer/answer/9214102) request a demonstration. Prepare a separate accessible English video showing Gmail disconnected, disclosure, grant, background bank alert, notification, ledger, edit/discard, denial or revocation and manual entry. Redact unrelated personal information. A final SMS video URL was not recorded. If the exception is unavailable, remove the permission and receiving feature from the Play build, update disclosures and submit a new compliant bundle. See [SMS exceptions](https://support.google.com/googleplay/android-developer/answer/10208820) and [prominent disclosure](https://support.google.com/googleplay/android-developer/answer/10144311).

## 7. Google Cloud, Gmail and OAuth verification

1. **Reported** Gmail API enabled in the OAuth project. **Observed** Web, Android and iOS clients. Verify the project number before changing credentials. Earlier consent showed an unfamiliar identifier and an unverified-app warning. Brand approval and restricted data access approval are separate.
2. **Branding** The earlier name field showed Expencircle. Use the public ExpenCircle identity consistently. Check logo, authorised domain `expencircle.com`, homepage, privacy policy, terms, support and developer contact addresses. The original screenshot used a personal support address. The dedicated support inbox was created later. Confirm the live fields.
3. **Domain ownership** Search Console DNS verification was discussed for the domain purchased at Spaceship. Use the authoritative DNS provider, root TXT host and Search Console's exact verification value. Confirm ownership in Search Console. No token or final DNS status is recorded here.
4. **Audience** External app. Testing originally showed one test user. OAuth test users and Play testers are independent lists. Check actual publishing status. Testing restricts access. An unverified production app may still show warnings and user limits. Avoid unnecessary status changes during review.
5. **Data Access** The screenshot showed `https://www.googleapis.com/auth/gmail.readonly` as the sole listed restricted permission and **Email reporting and monitoring** as the selected feature. Gmail consent is separate from sign-in. Verify the actual runtime scope list, including sign-in scopes, against the submitted configuration.
6. **Verification centre** Complete and publish branding as required. Check the data-access summary for intended use, scope justification and demo URL. Prepare for verification → Additional info → Summary → final submission. Saving fields or entering a YouTube URL alone does not prove submission. Check for a confirmation email and follow-up requests. [Submission instructions](https://support.google.com/cloud/answer/13461325).
7. **Confirmation questions** Personal only — No. Internal only — No. Development/testing/staging only — No if this is the production-ready public project, otherwise defer submission. WordPress SMTP only — No. Read both acknowledgements. Do not claim an assessment has been passed without evidence.

### Review correspondence and scope rationale

- **Observed, 24 December 2026** Google requested clearer least-privilege justification, resolution of a scope discrepancy, expanded English consent, a full feature demo, navigation and test access where required.
- **Reported** The justification and demo link were updated. The developer replied in the existing email thread. **Open** Reviewer access, final scope alignment, approval and any security assessment. Keep the private video, reviewer login and case identifiers in secure records.
- **Demo coverage** Profile & Settings → Bank alerts from Gmail → choose first-sync range → Connect Gmail. The first mailbox shows consent. The second mailbox is selected without completing authorization. Do not describe the second connection as fully demonstrated.
- The text below is explanatory copy. Retrieve the exact submission from Cloud Console before replying again.

### Scope justification reference

> ExpenCircle lets users opt in to import supported bank debit alerts. The app searches Gmail for recent alerts and reads matching message bodies on the device to extract transaction details. Headers alone can omit amounts, payees and payment references. The narrower gmail.metadata scope cannot read message bodies or support the Gmail search query used here. gmail.readonly permits mailbox-wide reading. ExpenCircle limits searches in its code and does not need to send, modify or delete email. Eligible entries are saved automatically. Possible duplicates can be reviewed. Users can edit entries, pause checks or revoke access. Saved fields may sync, appear in Family or be exported according to user settings.

### Reviewer access and navigation

Use a dedicated ExpenCircle reviewer login and supply installation or track access instructions when necessary. Reviewers authorize their own Gmail separately. A mailbox without a supported recent transaction alert can return zero results. Explain this prerequisite, account selection and the selected date range. Never send a personal Gmail password. Confirm the actual reviewer route works before claiming successful access.

### Current development behaviour and verification limits

- [Gmail service](../lib/services/gmail_alerts.dart) checks each enabled, unpaused mailbox on connection, launch and return. Automatic resume checks have a 30-second cooldown. Pull down on Home or use Sync now to force a check. The implementation does not continuously poll a closed app.
- Choose one to seven days for the first sync. Later checks search the last seven days without going back before the chosen start. Fifty matches is a page size. The client follows additional pages. Mailboxes may differ from the ExpenCircle sign-in address. Pausing checks and [revoking the Google connection](https://myaccount.google.com/connections) are separate actions. Saved expenses remain.
- Eligible debits in the chosen window can be logged automatically. Per-mailbox summaries distinguish SMS matches, Gmail entries and possible duplicates requiring review. Confirmed duplicate detection relies on the evidence available in the alert. Retest threaded alerts, different bank templates and matching SMS across accounts using controlled records. Do not promise complete coverage.
- The operator reported updating the demo URL. Confirm the exact submitted recording and timestamps in the review thread before reusing them. Do not publish private recordings or bank examples in this repository.
- Verify the shipped build separately for raw message handling, token storage, sync, Family visibility and export. Test consent, import, corrections and revocation. Earlier [recording notes](Gmail-verification.md) are historical. Verify iOS separately before including it in a claim.
- Restricted Gmail data may trigger CASA and annual reassessment. Local parsing alone does not settle applicability because derived records can leave the device. Record Google's actual determination. Do not use Gmail-derived data for ads or affiliate targeting. [Google assessment guidance](https://support.google.com/cloud/answer/13465431) · [Workspace user data policy](https://developers.google.com/workspace/workspace-api-user-data-developer-policy).

## 8. Google Play Billing and backend

- **Observed** Google Cloud → IAM and admin → Service accounts showed ExpenCircle Play Billing enabled with a key. Keep the service identity and key material in protected settings. Use a separate reviewer login.
- **Reported** Invited via Play Console → Manage account → Users and permissions. Confirm access is active for ExpenCircle, financial data/orders and managing orders/subscriptions. Avoid account administrator privileges. Confirm Google Play Android Developer API is enabled in the same Cloud project.
- **Reported** [Membership migration](../supabase/migrations/20261213000100_play_membership.sql) applied and [play-membership](../supabase/functions/play-membership/index.ts) deployed. Verify `PLAY_SERVICE_ACCOUNT_JSON` in Supabase Edge Function secrets without printing it. Check JWT verification, console-billing deployment and scheduled reconciliation. The existing plan calls for a secure five-minute job processing 50 due records per batch. These operational checks are open.
- [Native checkout](../android/app/src/main/kotlin/com/manav/expense/expense_tracker/PlayCheckout.kt) expects base plan `standard`, monthly for personal_monthly and annual for the other five. The following amounts are planning values from the original checklist, not verified live prices. Android displays Play prices. Changing web pricing does not change Play.

| ID | Period | Additional members | Proposed INR |
|---|---|---:|---:|
| personal_monthly | Monthly | 0 | 59 |
| personal_yearly | Annual | 0 | 399 |
| family_yearly_1 | Annual | 1 | 748 |
| family_yearly_2 | Annual | 2 | 1,097 |
| family_yearly_3 | Annual | 3 | 1,446 |
| family_yearly_4 | Annual | 4 | 1,795 |

**Open tests** Verify active products and India availability, licence testers, actual Play purchase, acknowledgement, plan and seat entitlement, cancellation, grace, expiry, refund, restore, incorrect account and duplicate callbacks. Confirm backend logs and reconciliation. Successful deployment alone is not a successful test purchase.

## 9. Firebase Analytics and Play Data safety

- [Firebase Console](https://console.firebase.google.com/project/expencircle/overview) → Analytics → Dashboard. Before SDK integration, the dashboard showed no daily active user data for 14 days and zero active users in the previous 30 minutes. The earlier implementation used Firebase Cloud Messaging. No historical app activity was recovered.
- **Observed locally in 1.1.1 (12)** The Android release APK contained the Analytics service, the expected Firebase app and project IDs, and eight disabled collection, advertising and screen-reporting defaults. [Usage metrics](../lib/services/usage_metrics.dart) sends fixed screen and action names only after opt-in. [The consent switch](../lib/widgets/usage_consent_tile.dart) is under Profile & Settings → Share app usage. The choice applies across accounts on that installation. iOS collection is deactivated.
- Custom actions cover manual expense creation, budget saves, Split, Gmail connection results and verified membership activation. They exclude account IDs, amounts, email content, transaction descriptions and receipts. Standard Firebase data can include an app instance ID, sessions, device model, app version, approximate location and automatic Play purchase metadata. Reconcile these separately with Play Data safety and the public privacy policy. Disabling usage analytics does not disable messaging or replace AdMob consent.
- **Open** Check developer traffic filtering before using [DebugView](https://firebase.google.com/docs/analytics/debugview). On an eligible Play-installed build, verify default-off and Keep off, then Allow analytics, inspect fixed event fields, switch off, restart and repeat. Use synthetic data. Reset debug mode when done. Automated tests used a recording test sink. They do not prove delivery to Firebase.

## 10. Google Search Console and website

| Evidence | Interpretation and next action |
|---|---|
| **Reported** Web performance through 20 December 2026 | 1 click, 80 impressions and average position 20.3. Warranty receipt had 14 impressions, hotel bill 9, trip photos 8 and UPI 7. All four had zero clicks. This sample is too small to diagnose a CTR or content problem. |
| **Reported** Page indexing on 18 December | 33 indexed, 8 discovered but not indexed. A live test of spending-analytics succeeded and it appeared in the sitemap. This does not establish indexing. |
| **Observed** Live [sitemap](https://www.expencircle.com/sitemap.xml) on 27 December | 70 URLs including 62 guides and [spending analytics](https://www.expencircle.com/discover/guides/spending-analytics). These counts refer to a later library than the original 48-guide audit. |

Use [Search Console](https://search.google.com/search-console) → expencircle.com → Performance → Search results → Web. Compare equal date ranges and review page and query data together. In Page indexing and URL inspection, check the last crawl and selected canonical separately from live accessibility. Confirm property ownership under the Google account used for OAuth domain verification. No new submission or indexing request was made during this handoff.

The public library lives in `web/discover`. Follow [guide maintenance](../scripts/FEATURE_GUIDES.md) and [the checker](../scripts/check_feature_guides.py) for content and link checks. Preserve established URLs and canonicals. Label illustrative examples and verify public feature and privacy claims against the released version.

## 11. Play update messages and native reviews

**Live admin, pending Android client.** The [editor](https://www.expencircle.com/admin/app-updates) was deployed separately. The live admin route and script were verified. The developer reported running the [migration](../supabase/migrations/20261227000100_play_update_messages.sql). The production read for code 12 returned HTTP 200 with no message. A live owner save was not tested. Merge `1ae4ecd` preserved the editor and SQL on main without triggering a build.

1. Open Management → App updates → Add update. Enter the **target** Play version code, version name, title (60 characters), message (240 characters), flexible or immediate flow, rocket or no illustration, and status. Save inactive until the message is ready. Editing this row does not upload or release an app.
2. [The client](../lib/services/play_prompts.dart) and [Android integration](../android/app/src/main/kotlin/com/manav/expense/expense_tracker/PlayPrompts.kt) were added **after** the signed 1.1.1 (12) bundle. Neither build 11 nor that bundle can show these prompts. No newer client was built during this handoff.
3. At launch, Google Play must offer an eligible update. The same target is capped at one prompt per app process and at least 24 hours between displays. The timer starts when displayed. A different target can qualify on a later launch. Ordinary resumes check for work in progress or a downloaded update. A confirmed inactive row suppresses the prompt. Missing copy or a failed lookup can use default text.
4. Flexible downloads can continue during use. Restart finishes installation. Immediate requests a full-screen Play flow when supported. The custom sheet can still be dismissed. Test with a lower Play version that already includes the integration and a higher eligible release.
5. Native reviews require at least seven days from the first recorded check, ten tracked manual saves and a 90-day cooldown between requests. A request resets the save counter. The client must be current and the session free of an update prompt. Google controls whether the card appears. Do not infer a submitted rating from a request.

## 12. Evidence to add at the next console visit

| Record | Value still needed |
|---|---|
| Play | Highest uploaded version code, latest closed release, tester eligibility, SMS decision, app icon status and current Data safety answers |
| OAuth | Current project and audience status, brand approval, Gmail case status, reviewer response and CASA decision |
| Sign-in | Verified Play certificate and successful login from the delivered release |
| Billing | Active product list, last successful licence purchase and reconciliation result |
| Production | Production access decision, final Data safety export, policy status and release date |
| Firebase | Play build tested, opt-in and opt-out evidence, DebugView result and developer traffic filter status |
| Search | Property, report date, comparable Web windows and URL inspection outcomes |
| Updates | First client build with the prompts, target version offered, cooldown, download and restart evidence |

Keep only non-sensitive status, date and evidence references here. Store credentials, signing files, tokens and private reviewer materials outside Git. The older [Play checklist](../PLAY_STORE_LAUNCH.md) and [pre-launch checklist](../PRE_LAUNCH_CHECKLIST.md) remain useful for procedures, but their release numbers and unchecked tasks are not live console state.
