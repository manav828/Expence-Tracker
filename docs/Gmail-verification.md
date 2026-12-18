# ExpenCircle Gmail verification

The local video at `output/Gmail-verification-DRAFT.mp4` is a rehearsal with sample data. Do not submit it. Use a dedicated account and remove draft labels only after replacing illustrative screens with the real flow.

## Scope justification for Google

ExpenCircle offers optional expense tracking from Indian bank debit alerts on Android and iOS. After separate consent, the app searches recent Gmail messages and reads matching headers and bodies on the phone to identify supported senders, amounts and payment details. Metadata alone cannot provide the debit details contained in the message body or support the required Gmail search. We request only https://www.googleapis.com/auth/gmail.readonly for this feature. Eligible new debits can create editable ledger entries automatically. Earlier matches can be reviewed or skipped. Raw emails and Gmail access tokens are not uploaded to ExpenCircle servers. Saved transaction fields can sync to cloud storage, appear in Family or be exported. Users can stop checks and revoke access. Manual expense entry works without Gmail.

## Record the final demonstration in English

1. Confirm the public [homepage](https://www.expencircle.com/), [feature](https://www.expencircle.com/gmail) and [policy](https://www.expencircle.com/privacy-policy#gmail-bank-alerts) are live and match the app. Verify the submitted project and client IDs against the release builds.
2. Use an isolated test account with a matching Gmail address and a supported recent debit alert. Disable SMS detection for the demonstration. Avoid recording passwords, OTPs, unrelated accounts, personal mail or bank identifiers.
3. Start on Home. Show manual entry is available. Open Profile & Settings → Bank alerts from Gmail. Show the disclosure, voluntary choice and Connect Gmail. Capture the actual release build’s sequence.
4. Replace chapter 4 with the full Google authorization flow, including account selection, app identity, expanded permission details and grant. Show each applicable OAuth client and the return to the app. Check the capture for protected black frames.
5. Replace chapter 7 with a real match. Show Check now, the resulting transaction in the ledger and how to edit or delete it. Show review or skip for an older alert where available. Explain cloud and Family sharing for saved fields. Never present sample fixtures as live results.
6. Show Stop checking and where to revoke access in Google Account connections. Explain that saved entries remain. Cover Android and iOS if both clients are submitted.
7. Review the entire recording. Upload the finished demo as unlisted on YouTube, check playback while signed out, and paste the URL in Google Auth Platform → Verification centre. Disclose any server processing of derived fields accurately.

[Google verification guidance](https://support.google.com/cloud/answer/13804565?hl=en) · [Restricted scope guidance](https://support.google.com/cloud/answer/15549135?hl=en)
