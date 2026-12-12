-- Read-only. Replace the email with the affected member's sign-in email.
-- Counts only. No transaction descriptions, amounts or receipts.
with target as (
  select id from auth.users where lower(email) = lower('replace-member@example.com')
), recent as (
  select user_id, count(*) as saved_since_dec_7,
    count(*) filter (where not family_hidden and coalesce(type,'expense')='expense'
      and amount > 0) as visible_expenses_since_dec_7,
    max(to_timestamp(expense_date/1000.0) at time zone 'Asia/Kolkata') as latest_entry_ist
  from public.user_expenses
  where user_id in (select id from target)
    and expense_date >= 1000 * extract(epoch from timestamptz '2026-12-07 00:00:00+05:30')
  group by user_id
)
select m.participating, m.individual_view_enabled, m.individual_view_from,
  coalesce(r.saved_since_dec_7,0) as saved_since_dec_7,
  coalesce(r.visible_expenses_since_dec_7,0) as visible_expenses_since_dec_7,
  r.latest_entry_ist
from target t left join public.finance_members m on m.account=t.id
left join recent r on r.user_id=t.id;
