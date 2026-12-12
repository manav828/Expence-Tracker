# ExpenCircle Android pre-launch checklist

Use a fresh copy for each release. Record the version, Git commit, tester and date in the release notes. Mark each item after checking the build that will ship.

## Gmail bank alerts

Android debug builds expose **Profile & Settings → Bank alerts from Gmail**. Release builds require explicit opt-in with `--dart-define=ENABLE_GMAIL_ALERTS=true`. Keep this flag off for public distribution until the following checks pass.

An Android launch with Gmail disabled can proceed independently of Gmail approval. Verify the feature is hidden in that release build.

### 1. Configure Google Cloud and Android signing

- [ ] Verify the Google project against the build's OAuth clients.
- [ ] Enable Gmail API and save only the additional gmail.readonly scope.
- [ ] Confirm the Android package com.manav.expense.expense_tracker and register debug, upload and Google Play app signing SHA-1 fingerprints for the relevant builds.
- [ ] Replace the current debug release signing configuration with the protected upload signing configuration before Play submission.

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
- [ ] Test the signed internal track on physical devices and confirm the public build flag only after approval.

## Final release check

- [ ] Confirm the version and build number, signing certificate, production backend and payment gateway environment.
- [ ] Run Flutter analysis and tests. Record any outstanding failures and their release impact.
- [ ] Install from the Play internal testing track. Test a fresh install and an upgrade with existing expenses.
- [ ] Verify sign-in, expense entry, Analytics totals, Family privacy, subscription access and sign-out.
- [ ] For a Gmail-enabled release, confirm the approved OAuth client and scope, then test consent and a real debit in the signed build.
- [ ] Record the release owner, staged rollout plan and steps for pausing the rollout if imports duplicate expenses or expose private data.

## References

[OAuth verification](https://support.google.com/cloud/answer/13461325) · [Workspace data policy](https://developers.google.com/workspace/workspace-api-user-data-developer-policy)
