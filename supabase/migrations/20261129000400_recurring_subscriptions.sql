begin;

create table public.billing_gateway_plans (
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

create table public.billing_subscriptions (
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

create unique index billing_sub_gateway_unique
  on public.billing_subscriptions(provider, gateway_subscription_id)
  where gateway_subscription_id is not null;

create index billing_sub_user_idx
  on public.billing_subscriptions(user_id, created_at desc);

alter table public.billing_orders
  add column subscription_id uuid references public.billing_subscriptions(id) on delete set null,
  add column cycle_number integer check (cycle_number is null or cycle_number > 0),
  add column gateway_invoice_id text;

create unique index billing_orders_sub_cycle_unique
  on public.billing_orders(subscription_id, cycle_number)
  where subscription_id is not null and cycle_number is not null;

create unique index billing_orders_gateway_invoice_unique
  on public.billing_orders(provider, gateway_invoice_id)
  where gateway_invoice_id is not null;

alter table public.family_seats
  add column subscription_id uuid references public.billing_subscriptions(id) on delete cascade;

create index family_seats_subscription_idx
  on public.family_seats(subscription_id)
  where subscription_id is not null;

alter table public.billing_gateway_plans enable row level security;
revoke all on public.billing_gateway_plans from public, anon, authenticated;
grant all on public.billing_gateway_plans to service_role;

alter table public.billing_subscriptions enable row level security;
revoke all on public.billing_subscriptions from public, anon, authenticated;
grant select on public.billing_subscriptions to authenticated;
grant all on public.billing_subscriptions to service_role;
create policy admin_read_subscriptions on public.billing_subscriptions
  for select to authenticated using (public.console_owner());
create policy own_subscriptions on public.billing_subscriptions
  for select to authenticated using (user_id = auth.uid());

create function public.touch_billing_subscription_updated_at() returns trigger
language plpgsql set search_path='' as $$
begin
  new.updated_at := now();
  return new;
end $$;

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

create function public.membership_begin_subscription(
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

  -- Reuse a recent unauthenticated checkout session if the plan & gateway match cleanly.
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

  -- Clean up abandoned uncaptured pending checkouts so switching provider or retrying reward works cleanly.
  delete from public.billing_orders o
  where o.user_id = buyer
    and o.status = 'pending'
    and o.payment_id is null
    and (
      o.subscription_id is not null
      or o.trial_discount
    );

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

create function public.billing_record_subscription_payment(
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

    -- Carry all Family seats seamlessly onto each renewal order without requiring re-acceptance.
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

create function public.billing_update_subscription_state(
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

create function public.console_audit_subscription_cancel(sub_key uuid, note text default null)
returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  insert into public.console_audit(actor, action, target, reason)
  values (auth.uid(), 'subscription_cancel', sub_key::text, nullif(trim(coalesce(note, '')), ''));
end $$;

grant all on public.billing_subscriptions, public.billing_gateway_plans to service_role;
revoke all on function
  public.membership_begin_subscription(uuid, text, text, text, text, text[], boolean, integer, integer),
  public.billing_record_subscription_payment(uuid, text, integer, timestamptz, timestamptz, timestamptz, text, text),
  public.billing_update_subscription_state(uuid, text, timestamptz, timestamptz, boolean),
  public.touch_billing_subscription_updated_at()
  from public, anon, authenticated;
grant execute on function
  public.membership_begin_subscription(uuid, text, text, text, text, text[], boolean, integer, integer),
  public.billing_record_subscription_payment(uuid, text, integer, timestamptz, timestamptz, timestamptz, text, text),
  public.billing_update_subscription_state(uuid, text, timestamptz, timestamptz, boolean)
  to service_role;
revoke all on function public.console_audit_subscription_cancel(uuid, text) from public, anon, authenticated;
grant execute on function public.console_audit_subscription_cancel(uuid, text) to authenticated;

commit;
