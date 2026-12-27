# ExpenCircle Gmail verification

The local video at `output/Gmail-verification-DRAFT.mp4` is a rehearsal with sample data. Do not submit it. Use a dedicated account and remove draft labels only after replacing illustrative screens with the real flow.

## Scope justification for Google

ExpenCircle offers optional expense tracking from Indian bank debit alerts on Android and iOS. After separate consent, the app searches recent Gmail messages and reads matching headers and bodies on the phone to identify supported senders, amounts and payment details. Metadata alone cannot provide the debit details contained in the message body or support the required Gmail search. We request only https://www.googleapis.com/auth/gmail.readonly for this feature. Eligible new debits can create editable ledger entries automatically. Earlier matches can be reviewed or skipped. Raw emails and Gmail access tokens are not uploaded to ExpenCircle servers. Saved transaction fields can sync to cloud storage, appear in Family or be exported. Users can stop checks and revoke access. Manual expense entry works without Gmail.

## Record the final demonstration in English

1. Confirm the public [homepage](https://www.expencircle.com/), [feature](https://www.expencircle.com/gmail) and [policy](https://www.expencircle.com/privacy-policy#gmail-bank-alerts) are live and match the app. Verify the submitted project and client IDs against the release builds.
2. Use one isolated ExpenCircle login and two test Google accounts with supported recent debit alerts. Disable SMS detection for the demonstration. Avoid recording passwords, OTPs, unrelated accounts, personal mail or bank identifiers.
3. Start on Home. Show manual entry is available. Open Profile & Settings → Bank alerts from Gmail. Show the disclosure, voluntary choice and Connect Gmail. Capture the actual release build’s sequence.
4. Replace chapter 4 with the full Google authorization flow, including account selection, app identity, expanded permission details and grant. Show each applicable OAuth client and the return to the app. Check the capture for protected black frames.
5. Replace chapter 7 with a real match. Show Sync all accounts, the resulting transaction in the ledger and how to edit or delete it. Show review or skip for a possible duplicate where available. Explain cloud and Family sharing for saved fields. Never present sample fixtures as live results.
6. Show Pause sync and Disconnect for one mailbox. Confirm the other mailbox and ExpenCircle login remain unchanged. Show where to revoke access in Google Account connections. Explain that saved entries remain. Cover Android and iOS if both clients are submitted.
7. Review the entire recording. Upload the finished demo as unlisted on YouTube, check playback while signed out, and paste the URL in Google Auth Platform → Verification centre. Disclose any server processing of derived fields accurately.

[Google verification guidance](https://support.google.com/cloud/answer/13804565?hl=en) · [Restricted scope guidance](https://support.google.com/cloud/answer/15549135?hl=en)

## Multi-account checks before release

- Confirm the Google project and each signed client allow the read-only Gmail flow. On iOS check the reversed client ID callback, consent, restart and Keychain refresh on a physical device. On Android test the account chooser and a cancelled grant.
- Verify the authorized mailbox under each address. Revoke one grant externally, sync both and confirm the other still imports. Switch ExpenCircle users mid-check and verify that no entries cross ledgers.
- With SMS enabled separately, replay a test debit with one reference through both mailboxes and SMS in each delivery order. Verify a single entry and notification. Test distinct references with the same amount, ambiguous alerts, an incoming credit and a manual review decision.
- Confirm the public Gmail page, consent and privacy policy describe multiple connections, local credential storage and mailbox-specific disconnection before publishing. Do not use actual customer data for recordings.
