-- Filter before pagination so each page contains only matching users.
begin;
create function public.console_users_filtered(
  search_text text default '', page_offset integer default 0, plan_filter text default 'All plans'
) returns table(user_id uuid,email text,plan text,joined_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if plan_filter not in ('All plans','Free','Plus','Family') then raise exception 'Invalid plan filter'; end if;
  return query
  select candidate.id, candidate.email::text, candidate.access_plan, candidate.created_at
  from (
    select u.id, u.email, u.created_at,
      case when public.console_plan(u.id) = 'Free' then 'Free'
        when exists (select 1 from public.billing_orders o
          where o.user_id=u.id and o.plan_kind='family' and public.membership_order_usable(o.id,true))
          or exists (select 1 from public.family_seats s join public.billing_orders o on o.id=s.order_id
            where s.member_id=u.id and o.plan_kind='family' and public.membership_order_usable(o.id,true))
        then 'Family' else 'Plus' end as access_plan
    from auth.users u
    where u.email ilike '%' || coalesce(search_text,'') || '%' or u.id::text=search_text
  ) candidate
  where plan_filter='All plans' or candidate.access_plan=plan_filter
  order by candidate.created_at desc,candidate.id
  limit 50 offset greatest(coalesce(page_offset,0),0);
end $$;
revoke all on function public.console_users_filtered(text,integer,text) from public,anon;
grant execute on function public.console_users_filtered(text,integer,text) to authenticated;
commit;
