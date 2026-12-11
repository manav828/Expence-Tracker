begin;

alter table public.plus_prices add column if not exists original_paise integer;
update public.plus_prices set original_paise=59900
where term='yearly' and amount_paise=39900 and original_paise is null;

create table if not exists public.family_prices (
  component text primary key check (component in ('family_base','family_member')),
  amount_paise integer not null check (amount_paise>=100),
  original_paise integer check (original_paise>=amount_paise)
);
alter table public.family_prices enable row level security;
revoke all on public.family_prices from public,anon,authenticated;
insert into public.family_prices
select 'family_base',amount_paise,original_paise from public.plus_prices where term='yearly'
union all select 'family_member',34900,null
on conflict do nothing;

create or replace function public.membership_pricing()
returns table (term text, amount_paise integer, original_paise integer)
language sql stable security definer set search_path='' as $$
  select p.term,p.amount_paise,p.original_paise from public.plus_prices p
  union all
  select f.component,f.amount_paise,f.original_paise from public.family_prices f
$$;
revoke all on function public.membership_pricing() from public;
grant execute on function public.membership_pricing() to anon,authenticated,service_role;

create or replace function public.console_set_membership_price(
  price_key text, original_price integer, promotion_price integer default null
) returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if original_price is null or original_price not between 100 and 100000000
    or (promotion_price is not null and (promotion_price<100 or promotion_price>=original_price))
  then raise exception 'Enter an original price of at least ₹1 and a lower promotional price'; end if;
  if price_key in ('monthly','yearly') then
    update public.plus_prices set amount_paise=coalesce(promotion_price,original_price),
      original_paise=original_price where term=price_key;
    if price_key='yearly' then
      update public.billing_settings set launch_offer=(promotion_price is not null) where id;
    end if;
  elsif price_key in ('family_base','family_member') then
    update public.family_prices set amount_paise=coalesce(promotion_price,original_price),
      original_paise=original_price where component=price_key;
  else raise exception 'Unknown price'; end if;
  insert into public.console_audit(actor,action,target,reason,details)
    values(auth.uid(),'price',price_key,'Membership pricing',
      jsonb_build_object('original',original_price,'promotion',promotion_price));
end $$;
revoke all on function public.console_set_membership_price(text,integer,integer) from public,anon;
grant execute on function public.console_set_membership_price(text,integer,integer) to authenticated;

create or replace function public.family_checkout_price(extra_seats integer)
returns integer language sql stable security definer set search_path='' as $$
  select b.amount_paise + extra_seats*m.amount_paise
  from public.family_prices b cross join public.family_prices m
  where b.component='family_base' and m.component='family_member'
$$;
revoke all on function public.family_checkout_price(integer) from public,anon,authenticated;
grant execute on function public.family_checkout_price(integer) to service_role;

alter table public.admin_family_grants
  add column if not exists seat_limit integer not null default 4 check (seat_limit between 0 and 4);

create or replace function public.console_family_grant_limit(head uuid)
returns integer language plpgsql stable security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  return coalesce((select g.seat_limit from public.admin_family_grants g where g.head_id=head),4);
end $$;
revoke all on function public.console_family_grant_limit(uuid) from public,anon;
grant execute on function public.console_family_grant_limit(uuid) to authenticated;

create or replace function public.console_grant_family(
  head uuid, until_at timestamptz, reason text, extra_member_limit integer
) returns void language plpgsql security definer set search_path='' as $$
declare grant_id_found uuid;
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if extra_member_limit is null or extra_member_limit not between 0 and 4 then
    raise exception 'Choose zero to four additional members';
  end if;
  perform public.console_grant_family(head,until_at,reason);
  delete from public.plan_overrides where user_id=head;
  select g.id into grant_id_found from public.admin_family_grants g where g.head_id=head for update;
  if (select count(*) from public.admin_family_invitations i
      where i.grant_id=grant_id_found and (i.member_id is not null or i.email not like '%@family-seat.invalid'))
      > extra_member_limit then
    raise exception 'Remove existing or reserved seats before lowering the member limit';
  end if;
  update public.admin_family_grants set seat_limit=extra_member_limit where id=grant_id_found;
  insert into public.console_audit(actor,action,target,reason,details)
    values(auth.uid(),'family_grant_limit',head::text,trim(reason),
      jsonb_build_object('until',until_at,'extra_member_limit',extra_member_limit));
end $$;
revoke all on function public.console_grant_family(uuid,timestamptz,text,integer) from public,anon;
grant execute on function public.console_grant_family(uuid,timestamptz,text,integer) to authenticated;

create or replace function public.console_user_family(head uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare grant_row public.admin_family_grants;
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  select g.* into grant_row from public.admin_family_grants g where g.head_id=head and g.ends_at>now();
  if grant_row.id is null then return null; end if;
  return jsonb_build_object(
    'endsAt', grant_row.ends_at,
    'seatLimit', grant_row.seat_limit,
    'reason', grant_row.reason,
    'seats', coalesce((
      select jsonb_agg(jsonb_build_object(
        'email', i.email,
        'accepted', i.member_id is not null,
        'memberId', i.member_id
      ) order by i.created_at, i.id)
      from public.admin_family_invitations i
      where i.grant_id=grant_row.id
        and (i.member_id is not null or i.email not like '%@family-seat.invalid')
    ), '[]'::jsonb)
  );
end $$;
revoke all on function public.console_user_family(uuid) from public,anon;
grant execute on function public.console_user_family(uuid) to authenticated;

create or replace function public.enforce_admin_family_seats()
returns trigger language plpgsql security definer set search_path='' as $$
declare capacity integer;
begin
  if new.member_id is null and new.email like '%@family-seat.invalid' then return new; end if;
  select g.seat_limit into capacity from public.admin_family_grants g where g.id=new.grant_id for update;
  if (select count(*) from public.admin_family_invitations i
      where i.grant_id=new.grant_id and i.email<>new.email
        and (i.member_id is not null or i.email not like '%@family-seat.invalid'))>=capacity then
    raise exception 'No unassigned Family seats';
  end if;
  return new;
end $$;
revoke all on function public.enforce_admin_family_seats() from public,anon,authenticated;
drop trigger if exists enforce_admin_family_seats on public.admin_family_invitations;
create trigger enforce_admin_family_seats before insert or update of member_id,email,grant_id
  on public.admin_family_invitations for each row execute function public.enforce_admin_family_seats();

-- Update the existing checkout and invite implementations without changing renewal contracts.
do $migration$
declare
  names text[] := array[
    'public.membership_begin_order(uuid,text,text,text,text[],boolean,integer)',
    'public.membership_begin_subscription(uuid,text,text,text,text,text[],boolean,integer,integer)',
    'public.family_invites(text,uuid,uuid,text)'
  ];
  name text;
  definition text;
begin
  foreach name in array names loop
    definition := pg_get_functiondef(to_regprocedure(name));
    if definition is null then raise exception 'Missing pricing dependency %', name; end if;
    if name like '%family_invites%' then
      if strpos(definition,'g.seat_limit into grant_id_found, extra_seats')>0 then continue; end if;
      if strpos(definition,'select g.id into grant_id_found')=0 then raise exception 'Unexpected invitation function'; end if;
      definition := replace(definition,'extra_seats constant integer := 4','extra_seats integer := 4');
      definition := replace(definition,'select g.id into grant_id_found','select g.id, g.seat_limit into grant_id_found, extra_seats');
    else
      if strpos(definition,'public.family_checkout_price(cardinality(emails))')>0 then continue; end if;
      if strpos(definition,'34900')=0 then raise exception 'Unexpected checkout function %', name; end if;
      definition := regexp_replace(definition,'(recurring_amount|amount) \+ cardinality\(emails\)\s*\*\s*34900',
        'public.family_checkout_price(cardinality(emails))');
      if strpos(definition,'public.family_checkout_price(cardinality(emails))')=0 then
        raise exception 'Could not update Family checkout pricing';
      end if;
    end if;
    execute definition;
  end loop;
end $migration$;

notify pgrst,'reload schema';
commit;
