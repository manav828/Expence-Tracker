begin;
create function public.personal_cloud_available()
returns boolean language sql stable security definer set search_path='' as $$
  select auth.uid() is not null and coalesce(
    (select plan <> 'Free' from public.plan_overrides
      where user_id=auth.uid() and until_at>now()),
    exists (select 1 from public.finance_owners())
    or exists (select 1 from public.billing_orders o
      where o.user_id=auth.uid() and public.membership_order_usable(o.id,true))
    or exists (select 1 from public.family_seats s
      where s.member_id=auth.uid() and public.membership_order_usable(s.order_id,true))
  );
$$;
revoke all on function public.personal_cloud_available() from public, anon;
grant execute on function public.personal_cloud_available() to authenticated;
commit;
