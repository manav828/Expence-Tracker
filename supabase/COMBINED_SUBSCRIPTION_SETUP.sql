-- ==============================================================================
-- ExpenCircle Combined Admin, Billing, Membership & Recurring Subscriptions Setup
-- ==============================================================================
-- Safe / idempotent to run in Supabase SQL Editor whether starting fresh or
-- upgrading from an earlier migration state. Includes:
--   1. public.app_notifications (Notifications Bell + Admin Messages)
--   2. Admin console, roles, overrides, settlements, refunds, sales & reports
--   3. Encrypted Vault payment gateway credentials (Cashfree / Razorpay)
--   4. Geography reporting (reporting_locations + console_report)
--   5. Membership launch, trials, 10% first-month offer, Family seats & 5 GB boosts
--   6. Recurring subscriptions across Monthly, Personal Yearly, and Family Yearly
-- ==============================================================================

begin;

-- ------------------------------------------------------------------------------
-- 1. Notifications table
-- ------------------------------------------------------------------------------
create table if not exists public.app_notifications (
  id text primary key,
  title text not null,
  message text not null,
  category text not null default 'promo' check (category in ('promo', 'update', 'tip')),
  cta_label text,
  cta_route text,
  is_active boolean not null default true,
  starts_at timestamptz not null default now(),
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

alter table public.app_notifications
  add column if not exists audience text not null default 'Everyone';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'app_notifications_audience_check'
      and conrelid = 'public.app_notifications'::regclass
  ) then
    alter table public.app_notifications
      add constraint app_notifications_audience_check
      check (audience in ('Everyone', 'Free', 'Plus'));
  end if;
end $$;

create index if not exists idx_app_notifications_active
  on public.app_notifications(is_active, starts_at desc);

alter table public.app_notifications enable row level security;

-- ------------------------------------------------------------------------------
-- 2. Admin Allowlist & MFA Helpers
-- ------------------------------------------------------------------------------
create table if not exists public.admin_owners (
  user_id uuid primary key references auth.users on delete cascade
);
alter table public.admin_owners enable row level security;
revoke all on public.admin_owners from public, anon, authenticated;

create or replace function public.console_owner() returns boolean
language sql stable security definer set search_path='' as $$
  select coalesce(auth.jwt()->>'aal' = 'aal2', false)
     and exists(select from public.admin_owners where user_id = auth.uid())
$$;

create or replace function public.console_is_listed() returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select from public.admin_owners where user_id = auth.uid())
$$;

-- ------------------------------------------------------------------------------
-- 3. Core Billing & Admin Tables
-- ------------------------------------------------------------------------------
create table if not exists public.billing_settings (
  id boolean primary key default true check (id),
  enabled boolean not null default false
);
alter table public.billing_settings
  add column if not exists launch_offer boolean not null default true,
  add column if not exists trial_eligible_from timestamptz not null default now();

insert into public.billing_settings(id) values (true) on conflict (id) do nothing;
alter table public.billing_settings enable row level security;
revoke all on public.billing_settings from public, anon, authenticated;
grant select on public.billing_settings to service_role;

create table if not exists public.plus_prices (
  term text primary key check (term in ('monthly', 'yearly')),
  amount_paise integer not null check (amount_paise between 100 and 1000000)
);
insert into public.plus_prices(term, amount_paise)
values ('monthly', 5900), ('yearly', 39900)
on conflict (term) do nothing;

create table if not exists public.billing_gateway_plans (
  id uuid primary key default gen_random_uuid(),
  provider text not null check (provider in ('cashfree', 'razorpay')),
  mode text not null check (mode in ('sandbox', 'live')),
  term text not null check (term in ('monthly', 'yearly')),
  plan_kind text not null check (plan_kind in ('personal', 'family')),
  seat_count integer not null default 0 check (seat_count between 0 and 4),
  amount_paise integer not null check (amount_paise > 0),
  gateway_plan_id text not null,
  created_at timestamptz not null default now(),
  unique (provider, mode, term, plan_kind, seat_count, amount_paise)
);

create table if not exists public.billing_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users on delete cascade,
  provider text not null check (provider in ('cashfree', 'razorpay')),
  mode text not null check (mode in ('sandbox', 'live')),
  term text not null check (term in ('monthly', 'yearly')),
  plan_kind text not null check (plan_kind in ('personal', 'family')),
  seat_count integer not null default 0 check (seat_count between 0 and 4),
  initial_amount_paise integer not null check (initial_amount_paise > 0),
  recurring_amount_paise integer not null check (recurring_amount_paise > 0),
  trial_discount boolean not null default false,
  gateway_plan_id text,
  gateway_subscription_id text,
  gateway_session_id text,
  status text not null default 'created' check (
    status in (
      'created',
      'authenticated',
      'active',
      'past_due',
      'paused',
      'cancelled',
      'completed',
      'expired'
    )
  ),
  cancel_at_period_end boolean not null default false,
  cancelled_at timestamptz,
  current_period_start timestamptz,
  current_period_end timestamptz,
  next_charge_at timestamptz,
  paid_cycles integer not null default 0 check (paid_cycles >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists billing_sub_gateway_unique
  on public.billing_subscriptions(provider, gateway_subscription_id)
  where gateway_subscription_id is not null;
create index if not exists billing_sub_user_idx
  on public.billing_subscriptions(user_id, created_at desc);

create table if not exists public.billing_orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users,
  provider text not null check (provider in ('cashfree', 'razorpay')),
  term text not null references public.plus_prices,
  amount_paise integer not null check (amount_paise > 0),
  gateway_order text,
  payment_id text,
  status text not null default 'pending' check (status in ('pending', 'paid')),
  paid_at timestamptz,
  access_from timestamptz,
  access_until timestamptz,
  created_at timestamptz not null default now(),
  unique (provider, payment_id)
);

alter table public.billing_orders
  add column if not exists reporting_country text,
  add column if not exists reporting_region text,
  add column if not exists plan_kind text not null default 'personal',
  add column if not exists trial_discount boolean not null default false,
  add column if not exists subscription_id uuid references public.billing_subscriptions(id) on delete set null,
  add column if not exists cycle_number integer,
  add column if not exists gateway_invoice_id text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'billing_orders_plan_kind_check'
      and conrelid = 'public.billing_orders'::regclass
  ) then
    alter table public.billing_orders
      add constraint billing_orders_plan_kind_check
      check (plan_kind in ('personal', 'family'));
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'billing_orders_cycle_number_check'
      and conrelid = 'public.billing_orders'::regclass
  ) then
    alter table public.billing_orders
      add constraint billing_orders_cycle_number_check
      check (cycle_number is null or cycle_number > 0);
  end if;
end $$;

create index if not exists billing_orders_user on public.billing_orders(user_id, access_until);
create unique index if not exists billing_gateway_order on public.billing_orders(provider, gateway_order);
create unique index if not exists billing_one_trial_reward on public.billing_orders(user_id) where trial_discount;
create unique index if not exists billing_orders_sub_cycle_unique
  on public.billing_orders(subscription_id, cycle_number)
  where subscription_id is not null and cycle_number is not null;
create unique index if not exists billing_orders_gateway_invoice_unique
  on public.billing_orders(provider, gateway_invoice_id)
  where gateway_invoice_id is not null;
create index if not exists reporting_orders_paid on public.billing_orders(paid_at) where status = 'paid';

create table if not exists public.billing_refunds (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.billing_orders,
  amount_paise integer not null check (amount_paise > 0),
  reason text not null,
  status text not null default 'pending' check (status in ('pending', 'processed', 'failed')),
  gateway_id text,
  processed_at timestamptz,
  created_at timestamptz default now()
);
create index if not exists billing_refunds_order on public.billing_refunds(order_id);
create index if not exists reporting_refunds_processed on public.billing_refunds(processed_at) where status = 'processed';

create table if not exists public.billing_settlements (
  order_id uuid primary key references public.billing_orders,
  reference text not null,
  fees_paise integer not null check (fees_paise >= 0),
  deposit_paise integer not null check (deposit_paise >= 0),
  settled_on date not null
);
create index if not exists reporting_settlements_date on public.billing_settlements(settled_on);

create table if not exists public.plan_overrides (
  user_id uuid primary key references auth.users,
  plan text not null check (plan in ('Free', 'Plus')),
  until_at timestamptz not null
);

create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users,
  description text not null check (length(trim(description)) between 5 and 2000),
  status text not null default 'Open' check (status in ('Open', 'In progress', 'Resolved')),
  created_at timestamptz not null default now()
);

create table if not exists public.console_audit (
  id bigint generated always as identity primary key,
  actor uuid not null,
  action text not null,
  target text,
  reason text,
  details jsonb,
  created_at timestamptz default now()
);

create table if not exists public.reporting_locations (
  user_id uuid primary key references auth.users on delete cascade,
  country text not null check (country ~ '^[A-Z]{2}$'),
  region text check (region is null or char_length(region) between 1 and 70)
);
alter table public.reporting_locations enable row level security;
revoke all on public.reporting_locations from public, anon, authenticated;

create table if not exists public.membership_trials (
  user_id uuid primary key references auth.users on delete cascade,
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  welcomed_at timestamptz,
  reward_prompted_at timestamptz,
  revealed_at timestamptz
);
alter table public.membership_trials enable row level security;
revoke all on public.membership_trials from public, anon, authenticated;

create table if not exists public.family_seats (
  order_id uuid not null references public.billing_orders on delete cascade,
  email text not null,
  member_id uuid references auth.users on delete set null,
  primary key (order_id, email)
);
alter table public.family_seats
  add column if not exists subscription_id uuid references public.billing_subscriptions(id) on delete cascade;

create index if not exists family_seats_email_idx on public.family_seats(email);
create index if not exists family_seats_member_idx on public.family_seats(member_id);
create index if not exists family_seats_subscription_idx
  on public.family_seats(subscription_id)
  where subscription_id is not null;
alter table public.family_seats enable row level security;
revoke all on public.family_seats from public, anon, authenticated;

-- ------------------------------------------------------------------------------
-- 4. RLS Policies for Admin & Customer Access
-- ------------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'plus_prices',
    'billing_settlements',
    'billing_orders',
    'billing_refunds',
    'plan_overrides',
    'support_tickets',
    'console_audit',
    'billing_subscriptions'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('drop policy if exists admin_read on public.%I', t);
    execute format('create policy admin_read on public.%I for select to authenticated using(public.console_owner())', t);
  end loop;
end $$;

drop policy if exists read_catalog on public.plus_prices;
create policy read_catalog on public.plus_prices for select to authenticated using (true);

drop policy if exists own_orders on public.billing_orders;
create policy own_orders on public.billing_orders for select to authenticated using (user_id = auth.uid());

drop policy if exists own_subscriptions on public.billing_subscriptions;
create policy own_subscriptions on public.billing_subscriptions for select to authenticated using (user_id = auth.uid());

drop policy if exists own_tickets on public.support_tickets;
create policy own_tickets on public.support_tickets for select to authenticated using (user_id = auth.uid());
grant insert(description) on public.support_tickets to authenticated;

drop policy if exists submit_ticket on public.support_tickets;
create policy submit_ticket on public.support_tickets for insert to authenticated with check (user_id = auth.uid());

-- ------------------------------------------------------------------------------
-- 5. Membership Plan Calculation & Admin Users / Actions
-- ------------------------------------------------------------------------------
create or replace function public.membership_order_usable(order_id uuid, current_only boolean)
returns boolean language sql stable security definer set search_path='' as $$
  select exists (
    select from public.billing_orders o
    where o.id = order_id
      and o.status = 'paid'
      and (not current_only or (o.access_from <= now() and o.access_until > now()))
      and o.amount_paise > (
        select coalesce(sum(r.amount_paise), 0)
        from public.billing_refunds r
        where r.order_id = o.id and r.status = 'processed'
      )
  )
$$;

create or replace function public.console_plan(uid uuid)
returns text language sql stable security definer set search_path='' as $$
  select case when uid = auth.uid() or public.console_owner() then coalesce(
    (select plan from public.plan_overrides where user_id = uid and until_at > now()),
    case
      when exists (select from public.billing_orders o where o.user_id = uid and public.membership_order_usable(o.id, true))
        or exists (select from public.family_seats s where s.member_id = uid and public.membership_order_usable(s.order_id, true))
        or exists (select from public.membership_trials t where t.user_id = uid and t.ends_at > now())
      then 'Plus'
      else 'Free'
    end
  ) end
$$;

drop policy if exists "Anyone signed in or anon can read active notifications" on public.app_notifications;
drop policy if exists visible_announcements on public.app_notifications;
create policy visible_announcements on public.app_notifications for select using (
  public.console_owner() or (
    is_active and starts_at <= now() and (expires_at is null or expires_at > now())
    and (audience = 'Everyone' or (auth.uid() is not null and audience = public.console_plan(auth.uid())))
  )
);
revoke insert, update, delete, truncate on public.app_notifications from public, anon, authenticated;

create or replace function public.console_users(search_text text default '', page_offset integer default 0)
returns table(user_id uuid, email text, plan text, joined_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  return query
    select u.id, u.email::text, public.console_plan(u.id), u.created_at
    from auth.users u
    where u.email ilike '%' || search_text || '%' or u.id::text = search_text
    order by u.created_at desc, u.id
    limit 50 offset greatest(page_offset, 0);
end $$;

create or replace function public.console_action(kind text, item jsonb) returns void
language plpgsql security definer set search_path='' as $$
declare
  target text := item->>'id';
  note text := trim(item->>'reason');
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  case kind
    when 'access' then
      if coalesce(length(note), 0) < 3 or (item->>'until')::timestamptz <= now() then
        raise exception 'Future expiry and reason required';
      end if;
      insert into public.plan_overrides values (target::uuid, item->>'plan', (item->>'until')::timestamptz)
      on conflict (user_id) do update set plan = excluded.plan, until_at = excluded.until_at;
    when 'settlement' then
      if not exists(select from public.billing_orders where id = target::uuid and status = 'paid') then
        raise exception 'Paid order required';
      end if;
      insert into public.billing_settlements
      values (target::uuid, item->>'reference', (item->>'fees')::int, (item->>'deposit')::int, (item->>'date')::date)
      on conflict (order_id) do update
        set reference = excluded.reference, fees_paise = excluded.fees_paise,
            deposit_paise = excluded.deposit_paise, settled_on = excluded.settled_on;
    when 'rollout' then
      update public.billing_settings set enabled = (item->>'enabled')::boolean where id;
    when 'restore' then
      if coalesce(length(note), 0) < 3 then raise exception 'Reason required'; end if;
      delete from public.plan_overrides where user_id = target::uuid;
    when 'price' then
      update public.plus_prices set amount_paise = (item->>'paise')::int where term = target;
    when 'ticket' then
      update public.support_tickets set status = item->>'status' where id = target::uuid;
    when 'publish' then
      if coalesce(length(trim(item->>'title')), 0) = 0
         or coalesce(length(trim(item->>'message')), 0) = 0
         or (item->>'expires')::timestamptz <= (item->>'starts')::timestamptz then
        raise exception 'Check message and schedule';
      end if;
      target := gen_random_uuid()::text;
      insert into public.app_notifications(id, title, message, category, audience, starts_at, expires_at)
      values (target, item->>'title', item->>'message', item->>'category', item->>'audience',
              (item->>'starts')::timestamptz, (item->>'expires')::timestamptz);
    when 'withdraw' then
      update public.app_notifications set is_active = false where id = target;
    else
      raise exception 'Unknown action';
  end case;
  insert into public.console_audit(actor, action, target, reason, details)
  values (auth.uid(), kind, target, note, item);
end $$;

create or replace function public.membership_launch_offer(activate boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if activate is null then raise exception 'Choose whether to enable the launch offer'; end if;
  update public.billing_settings set launch_offer = activate where id;
  update public.plus_prices set amount_paise = case when activate then 39900 else 59900 end where term = 'yearly';
  insert into public.console_audit(actor, action, target, details)
  values (auth.uid(), 'launch_offer', 'yearly', jsonb_build_object('active', activate));
end $$;

-- ------------------------------------------------------------------------------
-- 6. Encrypted Payment Gateway Credentials (Supabase Vault)
-- ------------------------------------------------------------------------------
create extension if not exists supabase_vault with schema vault;

create table if not exists public.billing_gateway_configs (
  provider text primary key check (provider in ('cashfree', 'razorpay')),
  mode text not null check (mode in ('sandbox', 'live')),
  secret_id uuid not null,
  active boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.billing_gateway_configs enable row level security;
revoke all on public.billing_gateway_configs from public, anon, authenticated;
create unique index if not exists billing_one_active_gateway
  on public.billing_gateway_configs(active) where active;

create or replace function public.console_gateway_status() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'provider', provider, 'mode', mode, 'active', active, 'updated_at', updated_at
    ) order by provider)
    from public.billing_gateway_configs
  ), '[]'::jsonb);
end $$;

create or replace function public.console_save_gateway(
  gateway_provider text, gateway_mode text, key_id text, api_secret text, webhook_secret text
) returns void language plpgsql security definer set search_path='' as $$
declare
  existing public.billing_gateway_configs;
  vault_id uuid;
  credentials text;
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if gateway_provider is null or gateway_provider not in ('cashfree', 'razorpay')
    or gateway_mode is null or gateway_mode not in ('sandbox', 'live')
    or coalesce(length(trim(key_id)), 0) not between 1 and 1024
    or coalesce(length(trim(api_secret)), 0) not between 1 and 1024
    or (gateway_provider = 'razorpay' and (
      coalesce(length(trim(webhook_secret)), 0) not between 1 and 1024
      or (gateway_mode = 'sandbox' and left(trim(key_id), 9) <> 'rzp_test_')
      or (gateway_mode = 'live' and left(trim(key_id), 9) <> 'rzp_live_')
    )) then
    raise exception 'Check the credentials and selected environment';
  end if;

  perform pg_advisory_xact_lock(981003);
  select * into existing from public.billing_gateway_configs where provider = gateway_provider;
  if existing.mode <> gateway_mode and exists (
    select 1 from public.billing_orders where provider = gateway_provider
  ) then
    raise exception 'Use a separate Supabase project to change environments after creating orders';
  end if;
  credentials := jsonb_build_object(
    'keyId', trim(key_id),
    'apiSecret', trim(api_secret),
    'webhookSecret', case when gateway_provider = 'cashfree' then trim(api_secret) else trim(webhook_secret) end
  )::text;
  if existing.secret_id is null then
    vault_id := vault.create_secret(credentials, 'expencircle_gateway_' || gateway_provider);
  else
    vault_id := existing.secret_id;
    perform vault.update_secret(vault_id, credentials);
  end if;

  insert into public.billing_gateway_configs values (
    gateway_provider, gateway_mode, vault_id, coalesce(existing.active, false), now()
  ) on conflict (provider) do update set
    mode = excluded.mode, active = excluded.active, updated_at = excluded.updated_at;
  insert into public.console_audit(actor, action, target, details) values (
    auth.uid(), 'gateway_credentials_saved', gateway_provider,
    jsonb_build_object('mode', gateway_mode)
  );
end $$;

create or replace function public.console_activate_gateway(gateway_provider text) returns void
language plpgsql security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  perform pg_advisory_xact_lock(981003);
  if not exists (select 1 from public.billing_gateway_configs where provider = gateway_provider) then
    raise exception 'Save credentials before activating this gateway';
  end if;
  update public.billing_gateway_configs set active = false where active;
  update public.billing_gateway_configs set active = true where provider = gateway_provider;
  insert into public.console_audit(actor, action, target)
  values (auth.uid(), 'gateway_activated', gateway_provider);
end $$;

create or replace function public.billing_gateway_config(gateway_provider text default null) returns jsonb
language sql stable security definer set search_path='' as $$
  select jsonb_build_object('provider', c.provider, 'mode', c.mode) || s.decrypted_secret::jsonb
  from public.billing_gateway_configs c
  join vault.decrypted_secrets s on s.id = c.secret_id
  where (gateway_provider is null and c.active) or c.provider = gateway_provider
$$;

-- ------------------------------------------------------------------------------
-- 7. Reporting Locations, Refunds, Sales & Geography Reports
-- ------------------------------------------------------------------------------
create or replace function public.reporting_location(
  country_code text default null, region_name text default null, save boolean default false
) returns jsonb language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null then raise exception 'Sign-in required'; end if;
  if save then
    if nullif(trim(country_code), '') is null then
      delete from public.reporting_locations where user_id = auth.uid();
    else
      insert into public.reporting_locations values (
        auth.uid(), upper(trim(country_code)), nullif(trim(region_name), '')
      ) on conflict (user_id) do update set country = excluded.country, region = excluded.region;
    end if;
  end if;
  return (
    select jsonb_build_object('country', country, 'region', region)
    from public.reporting_locations where user_id = auth.uid()
  );
end $$;

create or replace function public.snapshot_reporting_location() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  select country, region into new.reporting_country, new.reporting_region
  from public.reporting_locations where user_id = new.user_id;
  return new;
end $$;

drop trigger if exists snapshot_order_location on public.billing_orders;
create trigger snapshot_order_location before insert on public.billing_orders
  for each row execute function public.snapshot_reporting_location();

create or replace function public.record_refund_time() returns trigger
language plpgsql set search_path='' as $$
begin
  if new.status = 'processed' and old.processed_at is null then
    new.processed_at := now();
  end if;
  return new;
end $$;

drop trigger if exists set_refund_time on public.billing_refunds;
create trigger set_refund_time before update on public.billing_refunds
  for each row execute function public.record_refund_time();

create or replace function public.console_reserve_refund(order_key uuid, paise int, note text)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  o public.billing_orders;
  reserved int;
  rid uuid;
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  select * into strict o from public.billing_orders where id = order_key for update;
  select coalesce(sum(amount_paise), 0) into reserved
  from public.billing_refunds where order_id = o.id and status <> 'failed';
  if o.status <> 'paid' or paise <= 0 or paise > o.amount_paise - reserved or coalesce(length(trim(note)), 0) < 3 then
    raise exception 'Invalid refund amount or reason';
  end if;
  insert into public.billing_refunds(order_id, amount_paise, reason)
  values (o.id, paise, note) returning id into rid;
  insert into public.console_audit(actor, action, target, reason)
  values (auth.uid(), 'refund', rid::text, note);
  return rid;
end $$;

create or replace function public.console_report(from_date date, to_date date)
returns jsonb language plpgsql stable security definer set search_path='' as $$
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
        and o.amount_paise > (
          select coalesce(sum(r.amount_paise), 0)
          from public.billing_refunds r where r.order_id = o.id and r.status = 'processed'
        )
    )
    select jsonb_build_object(
      'daily', (select jsonb_agg(to_jsonb(d) order by day) from daily d),
      'previous', (
        select jsonb_build_object(
          'gross', coalesce(sum(gross), 0),
          'refunded', coalesce(sum(refunded), 0),
          'sales', coalesce(sum(sales), 0),
          'accounts', coalesce(sum(accounts), 0)
        )
        from event_days where day < from_date
      ),
      'breakdown', coalesce((select jsonb_agg(to_jsonb(b) order by gross desc) from breakdown b), '[]'::jsonb),
      'geography', coalesce((select jsonb_agg(to_jsonb(g) order by gross desc, accounts desc) from geo g), '[]'::jsonb),
      'checkout', (select to_jsonb(c) from checkout c),
      'paid_users', (select count(distinct user_id) from balances where access_from <= now() and access_until > now()),
      'due', (select count(*) from balances where access_until <= least(now(), end_at)),
      'renewed', (
        select count(*) from balances b
        where access_until <= least(now(), end_at)
          and exists (
            select from balances n
            where n.user_id = b.user_id and n.access_from = b.access_until and n.paid_at <= b.access_until
          )
      ),
      'fees', (select coalesce(sum(fees_paise), 0) from public.billing_settlements where settled_on between from_date and to_date),
      'deposited', (select coalesce(sum(deposit_paise), 0) from public.billing_settlements where settled_on between from_date and to_date),
      'pending_refunds', (select count(*) from public.billing_refunds where status = 'pending'),
      'open_tickets', (select count(*) from public.support_tickets where status <> 'Resolved')
    )
  );
end $$;

create or replace function public.console_sales(days integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare since_date date := (now() at time zone 'Asia/Kolkata')::date - least(greatest(days, 1), 366) + 1;
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  return (
    select jsonb_build_object('daily', coalesce(jsonb_agg(to_jsonb(d) order by d.day), '[]'::jsonb))
    from (
      select (paid_at at time zone 'Asia/Kolkata')::date as day, sum(amount_paise) paise, count(*) sales
      from public.billing_orders
      where status = 'paid' and paid_at >= since_date::timestamp at time zone 'Asia/Kolkata'
      group by 1
    ) d
  ) || jsonb_build_object(
    'paid_users', (
      select count(distinct user_id) from public.billing_orders o
      where access_from <= now() and access_until > now()
        and amount_paise > (select coalesce(sum(amount_paise), 0) from public.billing_refunds where order_id = o.id and status = 'processed')
    ),
    'deposited', (select coalesce(sum(deposit_paise), 0) from public.billing_settlements where settled_on >= since_date),
    'fees', (select coalesce(sum(fees_paise), 0) from public.billing_settlements where settled_on >= since_date),
    'open_tickets', (select count(*) from public.support_tickets where status <> 'Resolved'),
    'pending_refunds', (select count(*) from public.billing_refunds where status = 'pending')
  );
end $$;

create or replace function public.console_audience_size(segment text) returns bigint
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  return (select count(*) from auth.users where segment = 'Everyone' or public.console_plan(id) = segment);
end $$;

create or replace function public.membership_access() returns jsonb
language sql stable security definer set search_path='' as $$
  select jsonb_build_object('plan', coalesce(public.console_plan(auth.uid()), 'Free'), 'enabled', (select enabled from public.billing_settings where id))
$$;

-- ------------------------------------------------------------------------------
-- 8. Group Photo Storage Quotas & 5 GB / 48h Boosts
-- ------------------------------------------------------------------------------
create table if not exists public.photo_boost_allocations (
  user_id uuid primary key references auth.users on delete cascade,
  starts_at timestamptz not null,
  used integer not null check (used between 0 and 5)
);
create table if not exists public.group_photo_boosts (
  id uuid primary key default gen_random_uuid(),
  group_id text not null references public.split_groups(id) on delete cascade,
  user_id uuid references auth.users on delete set null,
  ends_at timestamptz not null
);
create index if not exists group_photo_boost_expiry on public.group_photo_boosts(group_id, ends_at);
alter table public.photo_boost_allocations enable row level security;
alter table public.group_photo_boosts enable row level security;
revoke all on public.photo_boost_allocations, public.group_photo_boosts from public, anon, authenticated;

create or replace function public.photo_paid_account(uid uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists (select from public.billing_orders o where o.user_id = uid and public.membership_order_usable(o.id, true))
      or exists (select from public.family_seats s where s.member_id = uid and public.membership_order_usable(s.order_id, true))
$$;

create or replace function public.photo_capacity_bytes(album text) returns bigint
language sql stable security definer set search_path='' as $$
  select (
    case when exists (
      select from public.split_groups g join auth.users u on u.id::text = g.user_id
      where g.id = album and (
        public.photo_paid_account(u.id)
        or exists(select from public.membership_trials t where t.user_id = u.id and t.ends_at > now())
      )
    ) then 2 else 1 end
    + 5 * (select count(*) from public.group_photo_boosts b where b.group_id = album and b.ends_at > now())
  ) * 1073741824::bigint
$$;

create or replace function public.membership_photo_boost(album text, apply_boost boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  allowed boolean;
  allocation public.photo_boost_allocations;
  anniversary timestamptz;
  first_coverage timestamptz;
begin
  if not exists (select from public.billing_settings where id and enabled) then
    if apply_boost then raise exception 'Photo boosts are currently paused'; end if;
    return null;
  end if;
  if uid is null or not exists (
    select from public.split_groups where id = album and user_id = uid::text
    union all
    select from public.split_members where group_id = album and user_id = uid::text
  ) then raise exception 'Join this group to manage photo space'; end if;
  allowed := public.photo_paid_account(uid);
  if allowed then
    select min(o.access_from) into first_coverage from public.billing_orders o
    where o.access_from <= now() and public.membership_order_usable(o.id, false)
      and (o.user_id = uid or exists (select from public.family_seats s where s.order_id = o.id and s.member_id = uid));
    anniversary := first_coverage + make_interval(years => extract(year from age(now(), first_coverage))::int);
  end if;
  if apply_boost then
    if not allowed then raise exception 'An active paid membership is required'; end if;
    perform pg_advisory_xact_lock(hashtextextended(uid::text, 892740));
    perform pg_advisory_xact_lock(hashtextextended(album, 892741));
    insert into public.photo_boost_allocations values (uid, anniversary, 0) on conflict(user_id) do nothing;
    update public.photo_boost_allocations set starts_at = anniversary, used = 0
      where user_id = uid and starts_at + interval '1 year' <= anniversary;
    update public.photo_boost_allocations set used = used + 1 where user_id = uid and used < 5;
    if not found then raise exception 'You have used your five included boosts'; end if;
    if exists (select from public.group_photo_boosts where group_id = album and ends_at > now()) then
      raise exception 'This group already has an active boost';
    end if;
    insert into public.group_photo_boosts(group_id, user_id, ends_at)
    values (album, uid, now() + interval '48 hours');
  end if;
  select * into allocation from public.photo_boost_allocations where user_id = uid;
  return jsonb_build_object(
    'capacityBytes', public.photo_capacity_bytes(album),
    'usedBytes', (select coalesce(sum(file_size_bytes), 0) from public.split_group_photos where group_id = album and expires_at > now()),
    'remaining', case when allowed then
      case when allocation.starts_at + interval '1 year' > anniversary then 5 - allocation.used else 5 end else 0 end,
    'endsAt', (select max(ends_at) from public.group_photo_boosts where group_id = album and ends_at > now())
  );
end $$;

create or replace function public.enforce_photo_quota() returns trigger
language plpgsql security definer set search_path='' as $$
declare used bigint;
begin
  if not exists (select from public.billing_settings where id and enabled) then return new; end if;
  if new.file_size_bytes is null or new.file_size_bytes <= 0 then raise exception 'Invalid photo size'; end if;
  new.created_at := now();
  new.expires_at := now() + interval '48 hours';
  perform pg_advisory_xact_lock(hashtextextended(new.group_id, 892741));
  select coalesce(sum(file_size_bytes), 0) into used from public.split_group_photos
    where group_id = new.group_id and expires_at > now();
  if used + new.file_size_bytes > public.photo_capacity_bytes(new.group_id) then
    raise exception 'This photo album is out of space';
  end if;
  return new;
end $$;

drop trigger if exists split_photo_quota on public.split_group_photos;
create trigger split_photo_quota before insert on public.split_group_photos
  for each row execute function public.enforce_photo_quota();

-- ------------------------------------------------------------------------------
-- 9. Recurring Subscriptions, Trials & Family Functions
-- ------------------------------------------------------------------------------
create or replace function public.touch_billing_subscription_updated_at() returns trigger
language plpgsql set search_path='' as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists set_billing_subscription_updated_at on public.billing_subscriptions;
create trigger set_billing_subscription_updated_at
  before update on public.billing_subscriptions
  for each row execute function public.touch_billing_subscription_updated_at();

create or replace function public.membership_launch(action text default 'status')
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  settings public.billing_settings;
  trial public.membership_trials;
  reward_order uuid;
  claimed boolean := false;
  first_purchase boolean;
  active_sub public.billing_subscriptions;
begin
  if uid is null then raise exception 'Sign-in required'; end if;
  select * into strict settings from public.billing_settings where id;
  select not exists (
    select from public.billing_orders o where o.user_id = uid and o.status = 'paid'
  ) and not exists (
    select from public.billing_subscriptions s
    where s.user_id = uid
      and s.status in ('authenticated', 'active', 'past_due', 'paused', 'completed')
  ) into first_purchase;

  if action = 'start' and settings.enabled then
    insert into public.membership_trials(user_id, ends_at)
    select uid, now() + interval '1 month' from auth.users u
    where u.id = uid and not u.is_anonymous and u.created_at >= settings.trial_eligible_from
      and public.console_plan(uid) = 'Free'
      and first_purchase
    on conflict do nothing;
  elsif action = 'welcome' then
    update public.membership_trials set welcomed_at = now()
      where user_id = uid and settings.enabled and welcomed_at is null and ends_at > now();
    claimed := found;
  elsif action = 'prompt' and first_purchase then
    update public.membership_trials set reward_prompted_at = now()
      where user_id = uid and settings.enabled and reward_prompted_at is null and revealed_at is null and ends_at <= now();
    claimed := found;
  elsif action = 'reveal' and settings.enabled and first_purchase then
    update public.membership_trials set revealed_at = coalesce(revealed_at, now())
      where user_id = uid and ends_at <= now();
  elsif action not in ('status', 'start', 'welcome', 'prompt', 'reveal') then
    raise exception 'Unknown membership action';
  end if;

  select * into trial from public.membership_trials where user_id = uid;
  select id into reward_order from public.billing_orders where user_id = uid and trial_discount and status = 'pending';
  select * into active_sub from public.billing_subscriptions s
  where s.user_id = uid
    and (
      s.status in ('authenticated', 'active', 'past_due', 'paused')
      or (s.status = 'cancelled' and coalesce(s.current_period_end, now() - interval '1 second') > now())
    )
  order by s.created_at desc
  limit 1;

  return jsonb_build_object(
    'enabled', settings.enabled,
    'launchOffer', settings.launch_offer,
    'plan', public.console_plan(uid),
    'trialEnds', trial.ends_at,
    'showWelcome', settings.enabled and coalesce(trial.ends_at > now() and trial.welcomed_at is null, false),
    'showRewardPrompt', settings.enabled and first_purchase and coalesce(trial.ends_at <= now() and trial.reward_prompted_at is null and trial.revealed_at is null, false),
    'claimed', claimed,
    'firstMonthOffer', settings.enabled and first_purchase and trial.user_id is null and public.console_plan(uid) = 'Free',
    'rewardAvailable', settings.enabled and first_purchase and coalesce(trial.ends_at <= now() and trial.revealed_at is null, false),
    'rewardUntil', case when first_purchase then trial.revealed_at + interval '1 month' end,
    'rewardOrder', reward_order,
    'rewardUsed', exists(select from public.billing_orders where user_id = uid and trial_discount and status = 'paid'),
    'activeSubscription', case when active_sub.id is null then null else jsonb_build_object(
      'id', active_sub.id,
      'provider', active_sub.provider,
      'mode', active_sub.mode,
      'term', active_sub.term,
      'planKind', active_sub.plan_kind,
      'seatCount', active_sub.seat_count,
      'initialAmountPaise', active_sub.initial_amount_paise,
      'recurringAmountPaise', active_sub.recurring_amount_paise,
      'status', active_sub.status,
      'cancelAtPeriodEnd', active_sub.cancel_at_period_end,
      'cancelledAt', active_sub.cancelled_at,
      'currentPeriodStart', active_sub.current_period_start,
      'currentPeriodEnd', active_sub.current_period_end,
      'nextChargeAt', active_sub.next_charge_at,
      'paidCycles', active_sub.paid_cycles
    ) end
  );
end $$;

create or replace function public.membership_family(accept_order uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  verified_email text;
  accepted_sub uuid;
begin
  if uid is null then raise exception 'Sign-in required'; end if;
  select lower(email) into verified_email from auth.users where id = uid and email_confirmed_at is not null;
  if accept_order is not null then
    update public.family_seats s set member_id = uid
    where s.order_id = accept_order and s.email = verified_email and (s.member_id is null or s.member_id = uid)
      and public.membership_order_usable(s.order_id, false)
      and exists(select from public.billing_orders o where o.id = s.order_id and o.access_until > now())
    returning s.subscription_id into accepted_sub;
    if not found then raise exception 'This invitation is unavailable for this account'; end if;
    if accepted_sub is not null then
      update public.family_seats s set member_id = uid
      where s.subscription_id = accepted_sub and s.email = verified_email and (s.member_id is null or s.member_id = uid);
    end if;
  end if;

  return jsonb_build_object(
    'owned', coalesce((
      select jsonb_agg(jsonb_build_object('email', s.email, 'accepted', s.member_id is not null, 'through', o.access_until) order by s.email)
      from (
        select distinct on (fs.email) fs.email, fs.member_id, fs.order_id
        from public.family_seats fs
        join public.billing_orders bo on bo.id = fs.order_id
        where bo.user_id = uid and bo.access_until > now() and public.membership_order_usable(fs.order_id, false)
        order by fs.email, bo.access_until desc
      ) s
      join public.billing_orders o on o.id = s.order_id
    ), '[]'::jsonb),
    'incoming', coalesce((
      select jsonb_agg(jsonb_build_object('order', s.order_id, 'starts', o.access_from, 'through', o.access_until) order by o.access_until desc)
      from (
        select distinct on (fs.email, coalesce(fs.subscription_id::text, fs.order_id::text)) fs.order_id, fs.email
        from public.family_seats fs
        join public.billing_orders bo on bo.id = fs.order_id
        where fs.email = verified_email and fs.member_id is null and bo.access_until > now() and public.membership_order_usable(fs.order_id, false)
        order by fs.email, coalesce(fs.subscription_id::text, fs.order_id::text), bo.access_until desc
      ) s
      join public.billing_orders o on o.id = s.order_id
    ), '[]'::jsonb)
  );
end $$;

create or replace function public.billing_capture(order_key uuid, payment_key text, paid_paise integer)
returns void language plpgsql security definer set search_path='' as $$
declare
  order_row public.billing_orders;
  starts_at timestamptz;
begin
  select * into strict order_row from public.billing_orders where id = order_key for update;
  if order_row.amount_paise <> paid_paise then raise exception 'Amount mismatch'; end if;
  if order_row.status = 'paid' then return; end if;
  perform pg_advisory_xact_lock(hashtextextended(order_row.user_id::text, 1));
  select greatest(
    now(),
    (select ends_at from public.membership_trials where user_id = order_row.user_id),
    max(o.access_until)
  ) into starts_at
  from public.billing_orders o
  where o.user_id = order_row.user_id and public.membership_order_usable(o.id, false);
  update public.billing_orders
  set status = 'paid',
      paid_at = now(),
      access_from = starts_at,
      access_until = starts_at + case order_row.term when 'yearly' then interval '1 year' else interval '1 month' end,
      payment_id = payment_key
  where id = order_key;
end $$;

create or replace function public.membership_begin_order(
  buyer uuid, gateway text, billing_term text, kind text, invite_emails text[],
  use_reward boolean, expected_amount integer
) returns public.billing_orders language plpgsql security definer set search_path='' as $$
declare
  base_amount int;
  amount int;
  emails text[];
  buyer_email text;
  order_row public.billing_orders;
begin
  if not exists (select from public.billing_settings where id and enabled) then raise exception 'Membership checkout is currently closed'; end if;
  if kind not in ('personal', 'family') or billing_term not in ('monthly', 'yearly') then raise exception 'Invalid plan'; end if;
  select amount_paise into strict base_amount from public.plus_prices where term = billing_term;
  select lower(email) into strict buyer_email from auth.users where id = buyer;
  select coalesce(array_agg(lower(trim(e))), '{}'::text[]) into emails from unnest(coalesce(invite_emails, '{}'::text[])) e;
  amount := base_amount;
  if kind = 'family' then
    if billing_term <> 'yearly' or use_reward or cardinality(emails) not between 1 and 4
      or exists(select from unnest(emails) e where e is null or e = buyer_email or char_length(e) > 254 or e !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$')
      or (select count(distinct e) from unnest(emails) e) <> cardinality(emails)
    then raise exception 'Family needs one to four distinct invitee emails and a yearly payment'; end if;
    amount := amount + cardinality(emails) * 34900;
  elsif cardinality(emails) > 0 then
    raise exception 'Family emails require a Family plan';
  end if;
  if use_reward then
    if billing_term <> 'monthly' then raise exception 'The reward applies to a single Personal monthly payment'; end if;
    perform pg_advisory_xact_lock(hashtextextended(buyer::text, 1));
    if exists (select from public.billing_orders where user_id = buyer and status = 'paid') then
      raise exception 'First purchase offer already used or unavailable';
    end if;
    if exists (select from public.membership_trials where user_id = buyer) and
      not exists (select from public.membership_trials where user_id = buyer and ends_at <= now()
      and revealed_at is not null and revealed_at + interval '1 month' > now()) then
      raise exception 'This reward is unavailable';
    end if;
    perform pg_advisory_xact_lock(hashtextextended(buyer::text, 892732));
    select * into order_row from public.billing_orders where user_id = buyer and trial_discount;
    if order_row.id is not null then
      if order_row.status <> 'pending' or order_row.provider <> gateway then raise exception 'This reward has already been reserved or used'; end if;
      if order_row.amount_paise <> expected_amount then raise exception 'Check the pending discounted order in payment history'; end if;
      return order_row;
    end if;
    amount := round(amount * 0.90);
  end if;
  if expected_amount is distinct from amount then raise exception 'The price changed. Refresh and review the plan again'; end if;
  insert into public.billing_orders(user_id, provider, term, amount_paise, plan_kind, trial_discount)
    values (buyer, gateway, billing_term, amount, kind, use_reward) returning * into order_row;
  insert into public.family_seats(order_id, email) select order_row.id, e from unnest(emails) e;
  return order_row;
end $$;

create or replace function public.membership_begin_subscription(
  buyer uuid,
  gateway text,
  gateway_mode text,
  billing_term text,
  kind text,
  invite_emails text[],
  use_reward boolean,
  expected_initial integer,
  expected_recurring integer
)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  base_amount integer;
  recurring_amount integer;
  initial_amount integer;
  emails text[];
  existing_emails text[];
  buyer_email text;
  sub_row public.billing_subscriptions;
  order_row public.billing_orders;
begin
  if not exists (select from public.billing_settings where id and enabled) then
    raise exception 'Membership checkout is currently closed';
  end if;
  if gateway not in ('cashfree', 'razorpay') or gateway_mode not in ('sandbox', 'live') then
    raise exception 'Payment configuration is unavailable';
  end if;
  if kind not in ('personal', 'family') or billing_term not in ('monthly', 'yearly') then
    raise exception 'Invalid plan';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(buyer::text, 982101));

  if exists (
    select from public.billing_subscriptions s
    where s.user_id = buyer
      and s.status in ('authenticated', 'active', 'past_due', 'paused')
      and not s.cancel_at_period_end
  ) then
    raise exception 'You already have an active auto-renewing subscription. Cancel it before starting a new plan.';
  end if;

  select amount_paise into strict base_amount from public.plus_prices where term = billing_term;
  select lower(email) into strict buyer_email from auth.users where id = buyer;
  select coalesce(array_agg(lower(trim(e)) order by lower(trim(e))), '{}'::text[]) into emails
  from unnest(coalesce(invite_emails, '{}'::text[])) e;

  recurring_amount := base_amount;
  if kind = 'family' then
    if billing_term <> 'yearly' or use_reward or cardinality(emails) not between 1 and 4
      or exists (
        select from unnest(emails) e
        where e is null or e = buyer_email or char_length(e) > 254
          or e !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
      )
      or (select count(distinct e) from unnest(emails) e) <> cardinality(emails)
    then
      raise exception 'Family needs one to four distinct invitee emails and a yearly payment';
    end if;
    recurring_amount := recurring_amount + cardinality(emails) * 34900;
  elsif cardinality(emails) > 0 then
    raise exception 'Family emails require a Family plan';
  end if;

  initial_amount := recurring_amount;
  if use_reward then
    if billing_term <> 'monthly' then
      raise exception 'The reward applies to a single Personal monthly payment';
    end if;
    if exists (select from public.billing_orders where user_id = buyer and status = 'paid')
      or exists (
        select from public.billing_subscriptions
        where user_id = buyer
          and status in ('authenticated', 'active', 'past_due', 'paused', 'completed')
      ) then
      raise exception 'First purchase offer already used or unavailable';
    end if;
    if exists (select from public.membership_trials where user_id = buyer) and
      not exists (
        select from public.membership_trials
        where user_id = buyer and ends_at <= now()
          and revealed_at is not null and revealed_at + interval '1 month' > now()
      ) then
      raise exception 'This reward is unavailable';
    end if;
    initial_amount := round(recurring_amount * 0.90);
  end if;

  if expected_initial is distinct from initial_amount or expected_recurring is distinct from recurring_amount then
    raise exception 'The price changed. Refresh and review the plan again';
  end if;

  select * into sub_row
  from public.billing_subscriptions s
  where s.user_id = buyer
    and s.status = 'created'
    and s.provider = gateway
    and s.mode = gateway_mode
    and s.term = billing_term
    and s.plan_kind = kind
    and s.seat_count = cardinality(emails)
    and s.initial_amount_paise = initial_amount
    and s.recurring_amount_paise = recurring_amount
    and s.trial_discount = use_reward
    and s.gateway_subscription_id is not null
    and s.created_at > now() - interval '75 minutes'
  order by s.created_at desc
  limit 1;

  if sub_row.id is not null then
    select coalesce(array_agg(email order by email), '{}'::text[]) into existing_emails
    from public.family_seats where subscription_id = sub_row.id;
    select * into order_row
    from public.billing_orders where subscription_id = sub_row.id and cycle_number = 1;
    if existing_emails is not distinct from emails and order_row.id is not null and order_row.status = 'pending' then
      return jsonb_build_object(
        'subscription', to_jsonb(sub_row),
        'order', to_jsonb(order_row),
        'inviteEmails', to_jsonb(emails)
      );
    end if;
  end if;

  delete from public.billing_orders o
  where o.user_id = buyer
    and o.status = 'pending'
    and o.payment_id is null
    and (o.subscription_id is not null or o.trial_discount);

  update public.billing_subscriptions
  set status = 'expired'
  where user_id = buyer and status = 'created';

  insert into public.billing_subscriptions(
    user_id, provider, mode, term, plan_kind, seat_count,
    initial_amount_paise, recurring_amount_paise, trial_discount
  ) values (
    buyer, gateway, gateway_mode, billing_term, kind, cardinality(emails),
    initial_amount, recurring_amount, use_reward
  ) returning * into sub_row;

  insert into public.billing_orders(
    user_id, provider, term, amount_paise, plan_kind, trial_discount,
    subscription_id, cycle_number
  ) values (
    buyer, gateway, billing_term, initial_amount, kind, use_reward,
    sub_row.id, 1
  ) returning * into order_row;

  insert into public.family_seats(order_id, subscription_id, email)
  select order_row.id, sub_row.id, e from unnest(emails) e;

  return jsonb_build_object(
    'subscription', to_jsonb(sub_row),
    'order', to_jsonb(order_row),
    'inviteEmails', to_jsonb(emails)
  );
end $$;

create or replace function public.billing_record_subscription_payment(
  sub_key uuid,
  payment_key text,
  paid_paise integer,
  cycle_start timestamptz default null,
  cycle_end timestamptz default null,
  next_charge timestamptz default null,
  gateway_invoice text default null,
  new_status text default 'active'
)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  sub_row public.billing_subscriptions;
  existing_order public.billing_orders;
  cycle1_order public.billing_orders;
  eff_start timestamptz;
  eff_end timestamptz;
  next_cycle integer;
  captured_order_id uuid;
begin
  select * into strict sub_row from public.billing_subscriptions where id = sub_key for update;
  perform pg_advisory_xact_lock(hashtextextended(sub_row.user_id::text, 1));

  if new_status not in ('authenticated', 'active', 'past_due', 'paused', 'cancelled', 'completed', 'expired') then
    raise exception 'Invalid subscription status';
  end if;

  select * into existing_order
  from public.billing_orders
  where provider = sub_row.provider and payment_id = payment_key
  limit 1;

  if existing_order.id is not null then
    update public.billing_subscriptions set
      status = case when status = 'cancelled' and cancel_at_period_end and new_status = 'active' then status else new_status end,
      current_period_start = coalesce(current_period_start, existing_order.access_from),
      current_period_end = greatest(coalesce(current_period_end, existing_order.access_until), coalesce(cycle_end, existing_order.access_until)),
      next_charge_at = coalesce(next_charge, next_charge_at)
    where id = sub_row.id;
    return existing_order.id;
  end if;

  select * into cycle1_order
  from public.billing_orders
  where subscription_id = sub_row.id and cycle_number = 1
  for update;

  if cycle1_order.id is not null and cycle1_order.status = 'pending' then
    if cycle1_order.amount_paise <> paid_paise then
      raise exception 'Amount mismatch';
    end if;
    eff_start := coalesce(cycle_start, now());
    eff_end := coalesce(
      cycle_end,
      next_charge,
      eff_start + case sub_row.term when 'yearly' then interval '1 year' else interval '1 month' end
    );
    update public.billing_orders set
      status = 'paid',
      paid_at = now(),
      access_from = eff_start,
      access_until = eff_end,
      payment_id = payment_key,
      gateway_invoice_id = coalesce(gateway_invoice, gateway_invoice_id)
    where id = cycle1_order.id;
    captured_order_id := cycle1_order.id;
    next_cycle := greatest(sub_row.paid_cycles, 1);
  else
    if paid_paise <> sub_row.recurring_amount_paise and paid_paise <> sub_row.initial_amount_paise then
      raise exception 'Amount mismatch';
    end if;
    next_cycle := sub_row.paid_cycles + 1;
    eff_start := coalesce(
      cycle_start,
      greatest(now(), coalesce(sub_row.current_period_end, now()))
    );
    eff_end := coalesce(
      cycle_end,
      next_charge,
      eff_start + case sub_row.term when 'yearly' then interval '1 year' else interval '1 month' end
    );
    insert into public.billing_orders(
      user_id, provider, term, amount_paise, plan_kind, trial_discount,
      status, paid_at, access_from, access_until, payment_id,
      subscription_id, cycle_number, gateway_invoice_id
    ) values (
      sub_row.user_id, sub_row.provider, sub_row.term, paid_paise, sub_row.plan_kind, false,
      'paid', now(), eff_start, eff_end, payment_key,
      sub_row.id, next_cycle, gateway_invoice
    ) returning id into captured_order_id;

    insert into public.family_seats(order_id, subscription_id, email, member_id)
    select distinct on (fs.email) captured_order_id, sub_row.id, fs.email, fs.member_id
    from public.family_seats fs
    where fs.subscription_id = sub_row.id
    order by fs.email, (fs.member_id is not null) desc
    on conflict (order_id, email) do update
      set member_id = coalesce(excluded.member_id, family_seats.member_id);
  end if;

  update public.billing_subscriptions set
    status = case when status = 'cancelled' and cancel_at_period_end and new_status = 'active' then status else new_status end,
    paid_cycles = greatest(paid_cycles, next_cycle),
    current_period_start = eff_start,
    current_period_end = greatest(coalesce(current_period_end, eff_end), eff_end),
    next_charge_at = case
      when cancel_at_period_end then null
      else coalesce(next_charge, eff_end)
    end
  where id = sub_row.id;

  return captured_order_id;
end $$;

create or replace function public.billing_update_subscription_state(
  sub_key uuid,
  next_status text,
  next_charge timestamptz default null,
  period_end timestamptz default null,
  mark_cancel_at_period_end boolean default null
)
returns void language plpgsql security definer set search_path='' as $$
declare
  sub_row public.billing_subscriptions;
begin
  select * into strict sub_row from public.billing_subscriptions where id = sub_key for update;
  if next_status not in ('created', 'authenticated', 'active', 'past_due', 'paused', 'cancelled', 'completed', 'expired') then
    raise exception 'Invalid subscription status';
  end if;

  update public.billing_subscriptions set
    status = next_status,
    cancel_at_period_end = coalesce(
      mark_cancel_at_period_end,
      case when next_status in ('cancelled', 'completed', 'expired') then true else cancel_at_period_end end
    ),
    cancelled_at = case
      when coalesce(mark_cancel_at_period_end, false) or next_status = 'cancelled' then coalesce(cancelled_at, now())
      else cancelled_at
    end,
    current_period_end = coalesce(period_end, current_period_end),
    next_charge_at = case
      when next_status in ('cancelled', 'completed', 'expired') or coalesce(mark_cancel_at_period_end, cancel_at_period_end) then null
      else coalesce(next_charge, next_charge_at)
    end
  where id = sub_key;
end $$;

create or replace function public.console_audit_subscription_cancel(sub_key uuid, note text default null)
returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  insert into public.console_audit(actor, action, target, reason)
  values (auth.uid(), 'subscription_cancel', sub_key::text, nullif(trim(coalesce(note, '')), ''));
end $$;

-- ------------------------------------------------------------------------------
-- 10. Permissions & Grants
-- ------------------------------------------------------------------------------
grant all on public.billing_orders, public.billing_refunds, public.plus_prices,
  public.billing_subscriptions, public.billing_gateway_plans to service_role;

revoke all on function
  public.billing_capture(uuid, text, integer),
  public.billing_gateway_config(text),
  public.membership_order_usable(uuid, boolean),
  public.membership_begin_order(uuid, text, text, text, text[], boolean, integer),
  public.membership_begin_subscription(uuid, text, text, text, text, text[], boolean, integer, integer),
  public.billing_record_subscription_payment(uuid, text, integer, timestamptz, timestamptz, timestamptz, text, text),
  public.billing_update_subscription_state(uuid, text, timestamptz, timestamptz, boolean),
  public.touch_billing_subscription_updated_at(),
  public.photo_paid_account(uuid),
  public.photo_capacity_bytes(text),
  public.enforce_photo_quota(),
  public.snapshot_reporting_location()
  from public, anon, authenticated;

grant execute on function
  public.billing_capture(uuid, text, integer),
  public.billing_gateway_config(text),
  public.membership_begin_order(uuid, text, text, text, text[], boolean, integer),
  public.membership_begin_subscription(uuid, text, text, text, text, text[], boolean, integer, integer),
  public.billing_record_subscription_payment(uuid, text, integer, timestamptz, timestamptz, timestamptz, text, text),
  public.billing_update_subscription_state(uuid, text, timestamptz, timestamptz, boolean)
  to service_role;

revoke all on function
  public.console_gateway_status(),
  public.console_save_gateway(text, text, text, text, text),
  public.console_activate_gateway(text),
  public.console_report(date, date),
  public.reporting_location(text, text, boolean),
  public.membership_launch(text),
  public.membership_family(uuid),
  public.membership_launch_offer(boolean),
  public.membership_photo_boost(text, boolean),
  public.console_audit_subscription_cancel(uuid, text)
  from public, anon, authenticated;

grant execute on function
  public.console_gateway_status(),
  public.console_save_gateway(text, text, text, text, text),
  public.console_activate_gateway(text),
  public.console_report(date, date),
  public.reporting_location(text, text, boolean),
  public.membership_launch(text),
  public.membership_family(uuid),
  public.membership_launch_offer(boolean),
  public.membership_photo_boost(text, boolean),
  public.console_audit_subscription_cancel(uuid, text)
  to authenticated;

-- Mobile Breakdown ad pilot
-- Only the last three display reservations are needed for both rolling limits.
create table if not exists public.breakdown_ad_caps (
  user_id uuid primary key references auth.users(id) on delete cascade,
  displays timestamptz[] not null
);
alter table public.breakdown_ad_caps enable row level security;
revoke all on public.breakdown_ad_caps from public, anon, authenticated;

create or replace function public.breakdown_ad_slot(reserve boolean default false)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  membership jsonb;
  recent timestamptz[];
  checked_at timestamptz;
begin
  -- Assign ~10% of accounts consistently across installs. Others stay ad-free.
  if uid is null or get_byte(uuid_send(uid), 0) >= 26 then return false; end if;
  if not exists (select from auth.users where id = uid and not is_anonymous)
    then return false; end if;

  membership := public.membership_launch('status');
  if (membership->>'enabled')::boolean is not true
    or membership->>'plan' is distinct from 'Free'
    or membership->'activeSubscription' is distinct from 'null'::jsonb
    or (membership->>'trialEnds')::timestamptz > now()
    then return false; end if;
  -- Protect the first month after sign-up even before an eligible mobile
  -- account visits Membership and starts its trial.
  if (membership->>'firstMonthOffer')::boolean and exists (
    select from auth.users u join public.billing_settings s on s.id
    where u.id = uid and u.created_at >= s.trial_eligible_from
      and u.created_at + interval '1 month' > now()
  ) then return false; end if;

  if reserve then perform pg_advisory_xact_lock(hashtextextended(uid::text, 0)); end if;
  checked_at := clock_timestamp();
  select array_agg(d order by d desc) into recent
  from public.breakdown_ad_caps c cross join lateral unnest(c.displays) as d
  where c.user_id = uid and d > checked_at - interval '168 hours';
  if cardinality(recent) >= 3 or recent[1] > checked_at - interval '24 hours'
    then return false; end if;

  if reserve then
    insert into public.breakdown_ad_caps(user_id, displays)
    values (uid, array_prepend(checked_at, recent))
    on conflict (user_id) do update set displays = excluded.displays;
  end if;
  return true;
end $$;
revoke all on function public.breakdown_ad_slot(boolean) from public, anon, authenticated;
grant execute on function public.breakdown_ad_slot(boolean) to authenticated;
commit;
