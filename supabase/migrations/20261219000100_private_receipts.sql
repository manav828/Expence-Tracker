-- Only current participants can open receipts attached to shared rows.
create or replace function public.can_read_receipt(p_receipt text, p_owner uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and (
    (p_receipt like 'r2-private:/media/receipts/' || p_owner::text || '/%' and exists (
      select 1 from public.user_expenses e
      join public.finance_members m on m.account = e.user_id and m.participating
      join public.finance_members viewer on viewer.household = m.household
        and viewer.account = auth.uid() and viewer.participating
      where e.user_id = p_owner and e.receipt_url = p_receipt
        and not e.family_hidden and e.amount > 0
        and (coalesce(e.type, 'expense') <> 'income' or m.shares_income)
        and m.household in (select public.finance_owners())
        and m.account in (select public.finance_household_accounts(m.household, false))
    )) or exists (
      select 1 from public.split_expenses e
      join public.split_members viewer on viewer.group_id = e.group_id
      join public.split_members uploader on uploader.group_id = e.group_id
      where viewer.user_id::text = auth.uid()::text and uploader.user_id::text = p_owner::text
        and e.receipt_url = p_receipt
        and p_receipt like 'r2-private:/media/split-receipts/' || p_owner::text || '/' || e.group_id::text || '/%'
    )
  );
$$;
revoke all on function public.can_read_receipt(text, uuid) from public, anon;
grant execute on function public.can_read_receipt(text, uuid) to authenticated;
