begin;

create table public.reporting_locations (
  user_id uuid primary key references auth.users on delete cascade,
  country text not null check (country ~ '^[A-Z]{2}$'),
  region text check (region is null or char_length(region) between 1 and 70)
);
alter table public.reporting_locations enable row level security;
revoke all on public.reporting_locations from public, anon, authenticated;

alter table public.billing_orders
  add column reporting_country text,
  add column reporting_region text;

create function public.reporting_location(country_code text default null, region_name text default null, save boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign-in required'; end if;
  if save then
    if nullif(trim(country_code), '') is null then
      delete from public.reporting_locations where user_id = auth.uid();
    else
      insert into public.reporting_locations values (auth.uid(), upper(trim(country_code)), nullif(trim(region_name), ''))
      on conflict (user_id) do update set country = excluded.country, region = excluded.region;
    end if;
  end if;
  return (select jsonb_build_object('country', country, 'region', region)
          from public.reporting_locations where user_id = auth.uid());
end $$;

create function public.snapshot_reporting_location() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  select country, region into new.reporting_country, new.reporting_region
  from public.reporting_locations where user_id = new.user_id;
  return new;
end $$;
create trigger snapshot_order_location before insert on public.billing_orders
for each row execute function public.snapshot_reporting_location();

create index if not exists reporting_orders_paid on public.billing_orders(paid_at) where status = 'paid';
create index if not exists reporting_refunds_processed on public.billing_refunds(processed_at) where status = 'processed';
create index if not exists reporting_settlements_date on public.billing_settlements(settled_on);

create function public.console_report(from_date date, to_date date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Kolkata')::date;
  start_at timestamptz;
  end_at timestamptz;
  previous_at timestamptz;
  previous_date date;
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if from_date is null or to_date is null or from_date > to_date
     or to_date - from_date > 365 or to_date > today then
    raise exception 'Choose a date range of up to 366 days ending today or earlier';
  end if;
  previous_date := from_date - (to_date - from_date + 1);
  previous_at := previous_date::timestamp at time zone 'Asia/Kolkata';
  start_at := from_date::timestamp at time zone 'Asia/Kolkata';
  end_at := (to_date + 1)::timestamp at time zone 'Asia/Kolkata';

  return (
    with
    paid as (
      select *, (paid_at at time zone 'Asia/Kolkata')::date as day
      from public.billing_orders
      where status = 'paid' and paid_at >= previous_at and paid_at < end_at
    ),
    refunds as (
      select amount_paise, (processed_at at time zone 'Asia/Kolkata')::date as day
      from public.billing_refunds
      where status = 'processed' and processed_at >= previous_at and processed_at < end_at
    ),
    signups as (
      select u.id, (u.created_at at time zone 'Asia/Kolkata')::date as day, l.country, l.region
      from auth.users u left join public.reporting_locations l on l.user_id = u.id
      where not coalesce(u.is_anonymous, false) and u.created_at >= previous_at and u.created_at < end_at
    ),
    events as (
      select day, amount_paise as gross, 0 as refunded, 1 as sales, 0 as accounts from paid
      union all select day, 0, amount_paise, 0, 0 from refunds
      union all select day, 0, 0, 0, 1 from signups
    ),
    event_days as (
      select day, sum(gross) as gross, sum(refunded) as refunded, sum(sales) as sales, sum(accounts) as accounts
      from events group by day
    ),
    daily as (
      select from_date + n as day, coalesce(d.gross, 0) as gross, coalesce(d.refunded, 0) as refunded,
             coalesce(d.sales, 0) as sales, coalesce(d.accounts, 0) as accounts
      from generate_series(0, to_date - from_date) n
      left join event_days d on d.day = from_date + n
    ),
    breakdown as (
      select term, provider, count(*) as sales, sum(amount_paise) as gross
      from paid where day >= from_date group by term, provider
    ),
    geo as (
      select country, region, sum(accounts) as accounts, sum(sales) as sales,
             sum(gross) as gross, count(distinct buyer) as buyers
      from (
        select country, region, 1 as accounts, 0 as sales, 0 as gross, null::uuid as buyer
        from signups where day >= from_date
        union all
        select reporting_country, reporting_region, 0, 1, amount_paise, user_id
        from paid where day >= from_date
      ) locations group by country, region
    ),
    checkout as (
      select count(*) as started, count(*) filter (where paid_at < end_at) as converted
      from public.billing_orders where created_at >= start_at and created_at < end_at and gateway_order is not null
    ),
    balances as (
      select o.user_id, o.access_from, o.access_until, o.paid_at
      from public.billing_orders o
      where o.status = 'paid' and o.access_until >= start_at
        and o.amount_paise > (select coalesce(sum(r.amount_paise),0)
          from public.billing_refunds r where r.order_id = o.id and r.status = 'processed')
    )
    select jsonb_build_object(
      'daily', (select jsonb_agg(to_jsonb(d) order by day) from daily d),
      'previous', (select jsonb_build_object(
        'gross', coalesce(sum(gross),0), 'refunded', coalesce(sum(refunded),0),
        'sales', coalesce(sum(sales),0), 'accounts', coalesce(sum(accounts),0))
        from event_days where day < from_date),
      'breakdown', coalesce((select jsonb_agg(to_jsonb(b) order by gross desc) from breakdown b), '[]'::jsonb),
      'geography', coalesce((select jsonb_agg(to_jsonb(g) order by gross desc, accounts desc) from geo g), '[]'::jsonb),
      'checkout', (select to_jsonb(c) from checkout c),
      'paid_users', (select count(distinct user_id) from balances where access_from <= now() and access_until > now()),
      'due', (select count(*) from balances where access_until <= least(now(), end_at)),
      'renewed', (select count(*) from balances b where access_until <= least(now(), end_at) and exists (
        select from balances n where n.user_id = b.user_id and n.access_from = b.access_until and n.paid_at <= b.access_until)),
      'fees', (select coalesce(sum(fees_paise),0) from public.billing_settlements where settled_on between from_date and to_date),
      'deposited', (select coalesce(sum(deposit_paise),0) from public.billing_settlements where settled_on between from_date and to_date),
      'pending_refunds', (select count(*) from public.billing_refunds where status = 'pending'),
      'open_tickets', (select count(*) from public.support_tickets where status <> 'Resolved')
    )
  );
end $$;

revoke all on function public.console_report(date, date), public.reporting_location(text, text, boolean),
  public.snapshot_reporting_location() from public, anon, authenticated;
grant execute on function public.console_report(date, date), public.reporting_location(text, text, boolean) to authenticated;

commit;
