begin;

-- Plan seats and ledger participation use the same eligible accounts.
-- Preserve existing members' sharing choices and explicitly left households.
create or replace function public.finance_enroll_family_accounts(head uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  if not exists (
    select 1 from public.admin_family_grants g
    where g.head_id=head and g.starts_at<=now() and g.ends_at>now()
  ) and not exists (
    select 1 from public.billing_orders o
    where o.user_id=head and o.plan_kind='family'
      and public.membership_order_usable(o.id,true)
  ) then return; end if;

  if not exists (
    select 1 from public.finance_household_accounts(head,false) a
    where not exists (
      select 1 from public.finance_members m where m.household=head and m.account=a
    )
  ) then return; end if;

  insert into public.finance_households(id) values(head) on conflict do nothing;
  insert into public.finance_members(household,account,label,individual_view_enabled)
    select head,u.id,left(coalesce(nullif(u.raw_user_meta_data->>'full_name',''),
      nullif(u.raw_user_meta_data->>'name',''),nullif(split_part(u.email,'@',1),''),'Family member'),60),true
    from public.finance_household_accounts(head,false) a
    join auth.users u on u.id=a
    order by u.id
    on conflict(household,account) do nothing;
  if found then
    update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=head;
  end if;
end $$;

create or replace function public.finance_enroll_from_seat()
returns trigger language plpgsql security definer set search_path='' as $$
declare head uuid;
begin
  if new.member_id is null then return null; end if;
  if tg_table_name='family_seats' then
    select o.user_id into head from public.billing_orders o where o.id=new.order_id;
  else
    select g.head_id into head from public.admin_family_grants g where g.id=new.grant_id;
  end if;
  if head is not null then perform public.finance_enroll_family_accounts(head); end if;
  return null;
end $$;

drop trigger if exists finance_enroll_paid_seat on public.family_seats;
drop trigger if exists finance_enroll_granted_seat on public.admin_family_invitations;
create trigger finance_enroll_paid_seat after insert or update of member_id
  on public.family_seats for each row execute function public.finance_enroll_from_seat();
create trigger finance_enroll_granted_seat after insert or update of member_id
  on public.admin_family_invitations for each row execute function public.finance_enroll_from_seat();

-- Discovery also covers newly activated orders and heads with no extra seats assigned yet.
do $$
begin
  if to_regprocedure('public.family_finance_unified(text,uuid,jsonb)') is null then
    alter function public.family_finance(text,uuid,jsonb) rename to family_finance_unified;
  end if;
end $$;
revoke all on function public.family_finance_unified(text,uuid,jsonb) from public,anon,authenticated;
create or replace function public.family_finance(action text,h uuid default null,p jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare head uuid; result jsonb;
begin
  if action='discover' and auth.uid() is not null then
    for head in select * from public.finance_owners() loop
      perform public.finance_enroll_family_accounts(head);
    end loop;
  end if;
  result := public.family_finance_unified(action,h,p);
  if action='individual_members' and exists(select 1 from public.finance_owners() owner where owner=h) then
    return coalesce((
      select jsonb_agg(item order by ordinal)
      from jsonb_array_elements(result) with ordinality as rows(item,ordinal)
      join public.finance_members m on m.household=h and m.id=(item->>'id')::uuid
      where m.account is null or m.account in (select * from public.finance_household_accounts(h,false))
    ),'[]'::jsonb);
  end if;
  return result;
end $$;
revoke all on function public.family_finance(text,uuid,jsonb) from public,anon;
grant execute on function public.family_finance(text,uuid,jsonb) to authenticated;
revoke all on function public.finance_enroll_family_accounts(uuid),public.finance_enroll_from_seat()
  from public,anon,authenticated;

do $$
declare head uuid;
begin
  for head in
    select g.head_id from public.admin_family_grants g where g.ends_at>now()
    union
    select o.user_id from public.billing_orders o
      where o.plan_kind='family' and public.membership_order_usable(o.id,true)
  loop
    perform public.finance_enroll_family_accounts(head);
  end loop;
end $$;

notify pgrst,'reload schema';
commit;
