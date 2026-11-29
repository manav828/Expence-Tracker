# ExpenCircle web admin

The web build contains the owner console at `/admin` and customer membership and support at `/membership`. Flutter Settings also links to the customer portal. For a plain local static server, open `/console/index.html` for the admin or append `?view=membership` for customers. The console configuration in `web/console/config.js` contains the project's public URL and publishable key. Point both it and Flutter at the same environment.

## Activate in a test project

1. Apply the app schema (including `app_notifications`), then the admin, gateway credentials and admin reports migrations in timestamp order. Use separate Supabase projects for sandbox and live billing.
2. Create or choose an existing password-authenticated owner account, verify its identity in Supabase Authentication, and enable TOTP in Supabase Auth. Insert that account's UUID from the trusted SQL editor:

   ```sql
   insert into public.admin_owners(user_id) values ('<verified-owner-uuid>');
   ```

3. Sign in at `/admin`. On first use, enter the displayed setup key into an authenticator. Enter its six-digit code. Privileged queries require both the owner allowlist and an MFA-verified session. Removing the owner's row revokes console access.
4. In the web admin, open **Payment integration**, select **Add credentials** for your provider and enter the sandbox credentials. Cashfree uses App ID and Secret key. Razorpay uses Key ID, Key secret and the webhook secret configured in Razorpay. Save the credentials, then select **Use for new payments**. Credentials are stored encrypted in Supabase Vault. To keep previous payments and refunds accessible, use replacement keys for the same merchant account and environment. Import existing Edge-secret credentials using their original environment.
5. Deploy the functions in the linked test project:

   ```sh
   supabase functions deploy console-billing
   supabase functions deploy console-payment-events --no-verify-jwt
   ```

   The event receiver authenticates the raw payload with the gateway signature. Register `https://<project>.supabase.co/functions/v1/console-payment-events` on the provider dashboard under **both** regular Payment/Refund webhooks and **Subscription webhooks** (`SUBSCRIPTION_PAYMENT_SUCCESS`, `SUBSCRIPTION_PAYMENT_FAILED`, `SUBSCRIPTION_PAYMENT_CANCELLED`, `SUBSCRIPTION_STATUS_CHANGED`, `SUBSCRIPTION_AUTH_STATUS` on Cashfree; `subscription.authenticated`, `subscription.activated`, `subscription.charged`, `subscription.cancelled`, `subscription.halted`, `subscription.paused`, and `refund.processed` on Razorpay). In Razorpay configure automatic capture and the same webhook secret stored above.
6. Open Settings in the admin and enable the web rollout **in the test project**. Verify subscription checkout, cancellation of checkout, delayed webhook capture, auto-renewal / cancellation, refund and a user-specific override before enabling it in production.

## Admin password recovery

In Supabase **Authentication → URL Configuration → Redirect URLs**, allow `https://expencircle.doneone.in/admin` (or your deployed admin URL). On the admin sign-in page enter the account email and select **Forgot password?**. The email link opens the admin password form. After saving the new password, sign in again and complete MFA.

## Billing behavior

For the launch membership flow and recurring subscriptions, apply `20261129000100_membership_launch.sql`, `20261129000200_group_photo_boosts.sql`, `20261129000300_first_month_offer.sql`, and `20261129000400_recurring_subscriptions.sql` after the admin reports migration. The boost migration expects the existing Split and Trip Photo Vault tables. Deploy both `console-billing` and `console-payment-events` before publishing the membership page. Start in a separate sandbox project and leave checkout paused until configuration is verified.

Personal starts at ₹59/month recurring and ₹399/year launch recurring. Under **Plans & pricing**, **End yearly launch offer** sets the yearly price for new subscriptions to ₹599/year. Family adds ₹349 per invited seat per year (auto-renewing yearly with seats carried forward across renewals). Pending invitations are listed under **Membership → Family invitations** after payment. **Share by email** opens the sender's email app.

New accounts created after the launch migration can receive a free month trial when membership is enabled. The 10% first-purchase reward applies to the first month of a Personal monthly subscription (`₹53.10` first month, then `₹59/month` recurring). The five group boosts reset per account on the first paid-access anniversary. A boost adds 5 GB of photo capacity for 48 hours.

Checkout creates real auto-renewing subscriptions on Cashfree Subscriptions (`x-api-version: 2025-01-01`) or Razorpay Subscriptions (`/v1/plans` + `/v1/subscriptions`). Each initial charge and automatic renewal writes a captured cycle record into `billing_orders` so Sales Report, Geography, Settlements, and Payment History stay complete. Customers or owners can cancel auto-renewal anytime; paid access remains active through `current_period_end`. Full refunds remove the refunded cycle's access, partial refunds keep it active, and manual Free/Plus overrides take precedence until expiry or removal. Price edits apply to new subscriptions.

The dashboard uses paid order amounts and completed refunds. Complimentary grants have no order. Record individual order allocations from gateway settlement statements under Settlements to track actual deposits and fees. The date filter uses India time.

Pending payments can be verified against the original gateway in Payments. A refund reserves its amount before submission. After a network timeout, check its status or retry the existing reservation using its original idempotency key. If changing the active provider, keep its existing configuration and webhook connection so previous orders can still be reconciled and refunded.

Rollout starts paused. The switch covers customer checkout and the web Plus limits. Existing recurring reminders remain available. Personal ledger data is outside the admin console.

## Admin reports

Apply `supabase/migrations/20261129000000_admin_reports.sql` for the redesigned Overview, Sales report and Geography pages. Date filters use India time. Geography uses an optional location preference in Membership. Signups use the current account preference and orders snapshot the preference at checkout. Previous orders and accounts without a saved location appear as Unknown.
