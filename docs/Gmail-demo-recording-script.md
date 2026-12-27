# ExpenCircle Gmail verification recording script

Project 399080992633 / expence-tracker-512608
Requested Gmail scope — https://www.googleapis.com/auth/gmail.readonly

## Prepare the recording

- Use the build and project the reviewer can access. Follow the review email for staging and user-cap instructions. Keep unverified access out of production traffic. Never use customer data.
- Set the app and Google screens to English. Use a dedicated test account with no existing grant, or revoke the previous grant on a dedicated test account before filming. Check that the app and Gmail review history are fresh. A previous import may already be marked as processed.
- Prepare two genuine, supported bank debit emails. Choose alerts inside the selected first-sync window, including one from yesterday. Supported debits across that window can import automatically. Use different amounts. Choose an alert with the amount in the body but absent from the subject. Avoid forwarded messages and handmade lookalikes. Check that the bank and message format work using a separate rehearsal alert.
- Disable SMS detection for the initial example and make sure the transaction is absent from the ledger. Do not expose passwords, codes, unrelated mail, full bank identifiers, balances, OAuth tokens or client secrets. Keep the app identity, permission wording and relevant amount readable. Review the final recording for protected black frames.
- Pick the correct controls. Single-account builds use Check now and Stop checking. The newer local build uses Sync all accounts and a menu beside each address. Only demonstrate features that work in the supplied build.
- Use full-screen phone footage. Keep each expanded permission visible for about five seconds. Suggested timings below are flexible. Replace bracketed words with actual visible details.

## 1. App and sign-in | 0:00–0:30

**Show** the app name and build, then Continue with Google. Record account selection and the actual sign-in consent. If a Gmail prompt appears on first launch, choose No, thanks for this first pass. Open the plus button and return without saving. Show that the example transaction is absent.

**Read aloud**

“ExpenCircle helps people track their spending. I’m signing in to my ExpenCircle account. I can enter an expense manually without connecting Gmail. Connecting a mailbox is a separate choice. Here is my ledger before I connect it.”

## 2. Source email | 0:30–1:00

**Show** the authentic bank email in the test mailbox. Point to the subject, then the relevant body line. Keep the amount and a safe merchant label visible. Show that SMS detection is off.

**Read aloud**

“This bank alert has a general subject line. The message body shows a debit of [amount] at [merchant]. I would normally have to open this email and enter the payment myself. I’ve disabled SMS detection so you can see what comes from Gmail.”

## 3. Optional connection | 1:00–1:30

**Show** Home > profile icon > Settings > Bank alerts from Gmail > Connect Gmail. Follow the build's actual order for choosing the address and reading the disclosure. Show both choices. Tap Connect Gmail to proceed.

**Read aloud**

“Here I can decide whether to connect Gmail. Google’s read-only permission covers the mailbox, not just bank alerts. ExpenCircle explains what it searches for and how saved expenses are handled. I’m choosing to connect this test mailbox.”

## 4. Full Google authorization | 1:30–2:15

**Show** every Google screen, including account choice and any testing warning. Expand Show all services if available, then See access details beside Gmail. Scroll slowly to show the entire permission, return to the consent screen and show the final grant. Leave the app name and permission visible. If the browser shows an address bar, show the OAuth client ID without revealing secrets. For a native sheet with no URL bar, capture the real sheet and separately show the matching public client ID and app identifier in the console. Explain the native limitation to the reviewer.

**Read aloud**

“This is Google’s permission screen for ExpenCircle. I’m expanding the Gmail permission so you can see exactly what it allows. The requested Gmail scope is gmail.readonly. ExpenCircle can read messages and settings. It cannot send, edit or delete email with this permission. I’ll grant access and return to ExpenCircle.”

## 5. Why narrower access fails | 2:15–2:45

**Show** the return to the app and the automatic check. If needed, tap Check now or Sync all accounts. Use small captions for the API calls without covering the result. Do not show live API logs.

**Read aloud**

“The first sync checks my selected days. Later checks cover up to seven days, respecting that starting date. The app follows additional pages of matching messages. It uses Gmail’s message search with the q parameter and reads matching messages in full format. The metadata scope cannot run that search or read the body. Labels alone cannot provide payment details. This is why ExpenCircle needs read-only message access.”

## 6. Verify the result | 2:45–3:30

**Show** Automatically logged, or the equivalent saved entry. Open the same payment from Home. Compare its actual amount and date with the email. Edit the category, save, run another check and show that the same alert has not produced another entry. Return to the original message if practical.

**Read aloud**

“Here is the [amount] payment from the email we just saw. ExpenCircle checked the sender and processed the alert on the phone. This entry uses the email arrival time. I can correct the category in my ledger. After another check, there is still one entry for this alert. The original email is unchanged.”

## 7. Review and data use | 3:30–4:00

**Show** an imported expense and tap it to edit. If Needs review contains a possible duplicate, compare the two payments. Choose Save separately only for a distinct payment or skip the duplicate. Show the actual storage or sharing controls available to the reviewer.

**Read aloud**

“Supported debits are saved automatically. I can edit the saved details. Confirmed duplicates are skipped and uncertain matches need review. Saved expense fields follow my storage settings and may be synced, shared with Family or exported. Skipping an alert does not delete the email.”

## 8. Multiple mailboxes | add 45–90 seconds only if included

**Show** Add another Gmail account, a second authorized test mailbox, the full grant, both account statuses and Sync all accounts. Show one real payment from each account if available. Demonstrate a possible duplicate only with a reproducible example. Pause one mailbox and show the other still works. Show the unchanged ExpenCircle login.

**Read aloud**

“My banks send alerts to different Google addresses. I authorize each mailbox separately. Both feed the same personal ledger and my ExpenCircle login stays the same. The app checks transaction references and amounts to avoid duplicate entries. If it cannot tell whether two similar alerts are separate payments, I can review them. I can pause one account independently.”

## 9. Stop access | 4:00–4:30 plus optional sections

**Show** Stop checking, or the address menu > Disconnect > confirmation. Show the saved ledger entry remains. Open https://myaccount.google.com/connections using the dedicated account and show where access can be revoked. Avoid revoking a grant the reviewer still needs.

**Read aloud**

“I’ve stopped future checks for this mailbox on this device. My existing expenses remain in ExpenCircle. I can also remove ExpenCircle’s Google authorization from my Google Account connections. Manual expense entry remains available.”

## Final checks

- Demonstrate each applicable OAuth client and every submitted scope. Include the real flow for each platform that uses Gmail. Show sign-in only on platforms that only use sign-in.
- Play back the uploaded video at normal speed. Confirm every permission is expanded and readable and no secrets appear. Use YouTube Unlisted and check the link while signed out.
- Include actual timestamps, review build access, navigation instructions and any required dedicated test access in the reply to the verified review thread. Do not put credentials in the video or description.

[Google verification requirements](https://support.google.com/cloud/answer/13464321?hl=en) | [Restricted scope demo guidance](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification) | [Gmail search](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.messages/list) | [Message formats](https://developers.google.com/workspace/gmail/api/reference/rest/v1/Format)
