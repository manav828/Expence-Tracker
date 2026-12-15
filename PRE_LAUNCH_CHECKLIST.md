# ExpenCircle mobile pre-launch checklist

Use a fresh copy for each release. Record the version, Git commit, tester and date in the release notes. Mark each item after checking the build that will ship.

## Gmail bank alerts

Android and iOS builds include **Profile & Settings → Bank alerts from Gmail** by default. Checking starts after the user connects Gmail. Complete the checks below before public distribution.

### 1. Configure Google Cloud and mobile signing

- [ ] Verify the Google project against the build's OAuth clients.
- [ ] Enable Gmail API and save only the additional gmail.readonly scope.
- [ ] In Google Auth Platform → Clients, check the iOS client in project 399080992633 has bundle ID `com.manav.expense.expenseTracker`. Match the client ID in AppConfig and reversed URL scheme in ios/Runner/Info.plist. If overriding GOOGLE_IOS_CLIENT_ID, change the URL scheme to match.
- [ ] Test a fresh signed iPhone build with a test Gmail account. Verify the Google callback, denied permission, wrong account, check on launch/resume (five-minute cooldown), Check now, review, dismiss and stop. No background polling or push delivery is promised.
- [ ] Confirm the Android package com.manav.expense.expense_tracker and register debug, upload and Google Play app signing SHA-1 fingerprints for the relevant builds.
- [ ] Back up the private upload key and follow [Android release instructions](PLAY_STORE_LAUNCH.md).

### 2. Test sign-in and consent

- [ ] Add consenting test users in Google Auth Platform → Audience.
- [ ] Use the same Google account on the device and in ExpenCircle.
- [ ] Verify basic login without Gmail consent, consent rejection, token expiry, reconnection, Stop checking, revocation through Google Account, sign-out and account switching.

### 3. Check transaction accuracy on a physical phone

- [ ] Compare real alerts with bank records.
- [ ] Check supported sender domains, authenticated headers, amount, date, payment method, false positives, two identical purchases, delayed SMS duplicates, retries, skipped messages and cross-device duplicates.
- [ ] Validate Family privacy, offline use and sync.
- [ ] The pilot checks 50 matches over seven days on open/resume and requires confirmation.
- [ ] Duplicate warnings use amount and time only.

### 4. Prepare privacy disclosures

- [ ] Publish accurate consent, privacy, Limited Use, data retention, deletion and disconnect instructions.
- [ ] Explain mailbox read permission, on-device parsing, local message IDs and downstream saved expense flows including backup, Sheets export and Family.
- [ ] Verify access tokens and email contents stay out of logs, analytics, advertising and backups.

### 5. Complete Google OAuth review

- [ ] Verify domain ownership, branding, support contacts and policy URLs.
- [ ] Prepare a reviewer demo video and scope justification.
- [ ] Follow Google's production submission process, obtain Gmail restricted-scope approval and document Google's assessment decision for derived data.
- [ ] Complete CASA and schedule reassessment if required.

### 6. Prepare Google Play release

- [ ] Complete Play Data safety, privacy, financial features, existing SMS permission declarations and reviewer app access instructions as applicable.
- [ ] Test the signed internal track on physical devices.

## Final release check

- [ ] Confirm the version and build number, signing certificate, production backend and payment gateway environment.
- [ ] Run Flutter analysis and tests. Record any outstanding failures and their release impact.
- [ ] Install from the Play internal testing track. Test a fresh install and an upgrade with existing expenses.
- [ ] Verify sign-in, expense entry, Analytics totals, Family privacy, subscription access and sign-out.
- [ ] Confirm the approved OAuth client and scope, then test consent and a real debit in the signed build.
- [ ] Record the release owner, staged rollout plan and steps for pausing the rollout if imports duplicate expenses or expose private data.

## References

[OAuth verification](https://support.google.com/cloud/answer/13461325) · [Workspace data policy](https://developers.google.com/workspace/workspace-api-user-data-developer-policy)
