# ExpenCircle Gmail verification response kit

Project 399080992633 / expence-tracker-512608

## Before replying

This audit covers local code, including unreleased multi-account work. The signed review build, Google Auth Platform settings, actual submitted video and email sender have not been verified. Use only the features present in the build Google can access.

- Open [Data Access](https://console.cloud.google.com/auth/scopes?project=expence-tracker-512608) in the correct project. Compare every submitted scope with the actual runtime consent flow on each submitted platform. Check the project number, OAuth client IDs, Android package and signing identity, and iOS bundle ID. Check any build-time client ID overrides. Keep sign-in scopes that are genuinely used and show that separate flow. Do not add other Gmail scopes or remove sign-in permissions just to match a screenshot.
- For Gmail the literal request is `https://www.googleapis.com/auth/gmail.readonly`. The Android request is in `MainActivity.kt`. The local iOS flow is in `lib/services/gmail_mailbox.dart`, with legacy handling in `lib/services/gmail_alerts.dart`. Ordinary authentication is in `lib/services/auth_service.dart`. The separate service-account operations for Firebase messaging and Android Publisher are not end-user Gmail permission requests.
- Use review-only access in staging as instructed by the reviewer. Keep unverified access away from production users. Do not change publishing status for the recording. Match the privacy page, in-app disclosures, recording, review build and instructions. The local website still describes Check now and Stop checking. The newer local app uses Sync all accounts and per-mailbox menus.
- Confirm exactly which saved fields reach cloud backup, Family sharing, Google Sheets, or other exports in the review build. Review the handling of derived data and assessment requirements before claiming any exemption.
- Verify the sender and project independently in Google Auth Platform. Provide dedicated, working ExpenCircle test access privately through a verified review channel if required. Never send passwords for personal Google accounts, OAuth secrets, tokens or recovery codes. Use isolated data and test the instructions from a clean install.

## Scope justification for Data Access

ExpenCircle lets users monitor spending by turning supported bank debit emails into editable expenses. Gmail access is optional. After separate consent, the phone searches each mailbox for bank alerts within the selected initial window, then up to seven days using Gmail users.messages.list with q. It reads matching messages using users.messages.get with format=full to check sender authentication and extract the debit amount, payment method, payee and transaction reference when present. These details can be present only in the body. gmail.metadata cannot use q or read bodies. Labels and profile information cannot supply payment details. gmail.readonly is the narrowest scope for this workflow. Eligible debits import automatically. Confirmed duplicates are skipped. Users review uncertain matches and can edit saved entries. No Gmail message is sent, modified or deleted. Saved transaction fields follow the user's backup, sharing and export settings.

If the reviewed build includes multi-account sync, also explain that users can authorize separate addresses for different banks. The app checks users.getProfile to verify the authorized address, keeps mailbox progress separate, checks for duplicate payments across sources and lets users pause or disconnect one account without switching the ExpenCircle login. Demonstrate each claim.

## New demonstration

1. Record in English with the actual review build. Show its version, sign-in and manual entry without Gmail. Use a dedicated account with an authentic, supported bank alert. Disable SMS detection for this portion to establish that Gmail produced the entry.
2. Show a safe example in Gmail where the subject omits the amount and the body supplies it. Mask sensitive identifiers while leaving the relevant fields readable. Do not fabricate a bank message. The parser checks sender authentication.
3. Open Profile & Settings > Bank alerts from Gmail. Show the disclosure, optional choice and Connect Gmail. Show account selection and the entire Google screen at readable size. Expand See access details and Show all services wherever available. Pause on expanded permissions before continuing. Record the real flow without black frames. Do not show passwords or tokens.
4. Return to the app. Run Check now or Sync all accounts, whichever appears in this build. Match the email amount and payee to the ledger entry. Show the automatic import and edit screen. Only show review or skip for an actual uncertain match.
5. Show editing a ledger entry and the unchanged source email. Explain that the app uses email arrival time and that saved fields follow storage and sharing settings. If included, demonstrate a second mailbox, one shared payment logged once, ambiguous payment review, and the unchanged app login.
6. Show Stop checking or Disconnect and the Google Account revocation location. Show that saved expenses remain. Cover each applicable OAuth client. Verify the final video link works when signed out.

## Draft email after completing the checks

Hello Google Third-Party Data Safety Team,

Thank you for reviewing ExpenCircle, project 399080992633 (expence-tracker-512608).

[Insert the verified justification above, adapted to the build provided.]

[Describe the actual Data Access comparison, any changes made and the exact scopes demonstrated. Include the client platforms and build version.]

The new demonstration is available at [accessible video URL]. Expanded Google consent appears at [timestamp]. The email-to-ledger example appears at [timestamp]. Review and disconnection appear at [timestamp].

To test, open [review build link and access instructions], sign in using [dedicated ExpenCircle test access procedure], then go to Profile & Settings > Bank alerts from Gmail > Connect Gmail. Authorize the test mailbox and return to the app. Select [actual sync control]. Open Home to inspect the saved transaction. Return to Bank alerts from Gmail to review possible duplicates and [actual disconnect control].

[Include the verified test setup, access method, sample alert availability and any remaining prerequisites. Remove all placeholders before sending.]

Thank you,
ExpenCircle team

## Google references

- [Gmail scope definitions](https://developers.google.com/workspace/gmail/api/auth/scopes)
- [Message search and metadata restriction](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.messages/list)
- [Full message format](https://developers.google.com/workspace/gmail/api/reference/rest/v1/Format)
- [Google Workspace user data policy](https://developers.google.com/workspace/gmail/api/policy)
- [Restricted scope verification](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification)
