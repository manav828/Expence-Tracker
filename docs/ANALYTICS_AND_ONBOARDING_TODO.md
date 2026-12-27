# ExpenCircle UI and onboarding tasks

## First priority â€” Analytics
- [x] Implement Option 2 in Flutter. Keep the themed tabs, independent expense and income totals and comparisons when collapsed, existing chart interactions, editable transactions and calendar.

## Split invitations
- [x] Share /join/ links with an eight-character code. Handle native links on launch and while running, preserve pending codes during sign-in and keep the Vercel browser redirect.
- [x] Show group and inviter before joining. Clear stale details when the code changes. For generic codes, label the creator separately and indicate that the sender is unavailable.
- [x] Add a migration for member-specific codes. Check membership again on join and invalidate aliases when a member is removed or the group code changes.

## Add Spend
- [x] Use one walkthrough for income and expenses, respecting either prior completion per account and manual replay. Category and payment pickers remain part of data entry.
- [x] Put receipt and privacy controls inside the corresponding card below the date, with separation between entries.

## Release verification still required
- [ ] Apply supabase/migrations/20261222000100_split_invite_preview.sql to a local test database after existing migrations. Run supabase/tests/split_invite_preview.sql and split_invite_membership.sql before rollout. Without the migration, sharing falls back to the existing group code.
- [ ] Verify the Android signing fingerprint against the hosted assetlinks.json. Enable Associated Domains for the signed iOS app. Set IOS_APP_ID_PREFIX to the verified Apple App ID prefix when running scripts/package_web.py and check the generated association file at /.well-known/apple-app-site-association.
- [ ] Test installed cold and warm launches, signed-out continuation, existing membership and browser fallback on devices. Previously shared /app/?code= URLs remain web links.
- [ ] Verify two separate receipt uploads, removal and saving with live storage. Confirm Add Spend completion persists after a device restart.
