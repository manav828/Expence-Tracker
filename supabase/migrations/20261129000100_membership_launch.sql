begin;

update public.plus_prices set amount_paise = 5900 where term = 'monthly';
update public.plus_prices set amount_paise = 39900 where term = 'yearly';
alter table public.billing_settings
  add column launch_offer boolean not null default true,
  add column trial_eligible_from timestamptz not null default now();
alter table public.billing_orders
  add column plan_kind text not null default 'personal' check (plan_kind in ('personal','family')),
  add column trial_discount boolean not null default false;

create table public.membership_trials (
  user_id uuid primary key references auth.users on delete cascade,
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  welcomed_at timestamptz,
  reward_prompted_at timestamptz,
  revealed_at timestamptz
);
create table public.family_seats (
  order_id uuid not null references public.billing_orders on delete cascade,
  email text not null,
  member_id uuid references auth.users on delete set null,
  primary key (order_id,email)
);
alter table public.membership_trials enable row level security;
alter table public.family_seats enable row level security;
revoke all on public.membership_trials, public.family_seats from public, anon, authenticated;

create unique index billing_one_trial_reward on public.billing_orders(user_id) where trial_discount;
create index family_seats_email_idx on public.family_seats(email);
create index family_seats_member_idx on public.family_seats(member_id);

create function public.membership_launch_offer(activate boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if activate is null then raise exception 'Choose whether to enable the launch offer'; end if;
  update public.billing_settings set launch_offer=activate where id;
  update public.plus_prices set amount_paise=case when activate then 39900 else 59900 end where term='yearly';
  insert into public.console_audit(actor,action,target,details)
    values(auth.uid(),'launch_offer','yearly',jsonb_build_object('active',activate));
end $$;

create function public.membership_order_usable(order_id uuid, current_only boolean)
returns boolean language sql stable security definer set search_path='' as $$
  select exists (
    select from public.billing_orders o where o.id = order_id and o.status = 'paid'
      and (not current_only or (o.access_from <= now() and o.access_until > now()))
      and o.amount_paise > (select coalesce(sum(r.amount_paise),0) from public.billing_refunds r
        where r.order_id=o.id and r.status='processed')
  )
$$;

create or replace function public.console_plan(uid uuid)
returns text language sql stable security definer set search_path='' as $$
  select case when uid=auth.uid() or public.console_owner() then coalesce(
    (select plan from public.plan_overrides where user_id=uid and until_at>now()),
    case when exists (select from public.billing_orders o where o.user_id=uid and public.membership_order_usable(o.id,true))
          or exists (select from public.family_seats s where s.member_id=uid and public.membership_order_usable(s.order_id,true))
          or exists (select from public.membership_trials t where t.user_id=uid and t.ends_at>now())
      then 'Plus' else 'Free' end) end
$$;

create function public.membership_launch(action text default 'status')
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  settings public.billing_settings;
  trial public.membership_trials;
  reward_order uuid;
  claimed boolean := false;
begin
  if uid is null then raise exception 'Sign-in required'; end if;
  select * into strict settings from public.billing_settings where id;
  if action = 'start' and settings.enabled then
    insert into public.membership_trials(user_id,ends_at)
    select uid, now()+interval '1 month' from auth.users u
    where u.id=uid and not u.is_anonymous and u.created_at>=settings.trial_eligible_from
      and public.console_plan(uid)='Free'
      and not exists (select from public.billing_orders o where o.user_id=uid and o.status='paid')
    on conflict do nothing;
  elsif action = 'welcome' then
    update public.membership_trials set welcomed_at=now()
      where user_id=uid and settings.enabled and welcomed_at is null and ends_at>now();
    claimed := found;
  elsif action = 'prompt' then
    update public.membership_trials set reward_prompted_at=now()
      where user_id=uid and settings.enabled and reward_prompted_at is null and revealed_at is null and ends_at<=now();
    claimed := found;
  elsif action = 'reveal' and settings.enabled then
    update public.membership_trials set revealed_at=coalesce(revealed_at,now()) where user_id=uid and ends_at<=now();
  elsif action not in ('status','start','welcome','prompt','reveal') then
    raise exception 'Unknown membership action';
  end if;
  select * into trial from public.membership_trials where user_id=uid;
  select id into reward_order from public.billing_orders where user_id=uid and trial_discount and status='pending';
  return jsonb_build_object(
    'enabled', settings.enabled, 'launchOffer', settings.launch_offer,
    'plan', public.console_plan(uid), 'trialEnds', trial.ends_at,
    'showWelcome', settings.enabled and coalesce(trial.ends_at>now() and trial.welcomed_at is null,false),
    'showRewardPrompt', settings.enabled and coalesce(trial.ends_at<=now() and trial.reward_prompted_at is null and trial.revealed_at is null,false),
    'claimed', claimed,
    'rewardAvailable', settings.enabled and coalesce(trial.ends_at<=now() and trial.revealed_at is null,false),
    'rewardUntil', trial.revealed_at+interval '1 month', 'rewardOrder', reward_order,
    'rewardUsed', exists(select from public.billing_orders where user_id=uid and trial_discount and status='paid')
  );
end $$;

create function public.membership_family(accept_order uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  verified_email text;
begin
  if uid is null then raise exception 'Sign-in required'; end if;
  select lower(email) into verified_email from auth.users where id=uid and email_confirmed_at is not null;
  if accept_order is not null then
    update public.family_seats s set member_id=uid
    where s.order_id=accept_order and s.email=verified_email and (s.member_id is null or s.member_id=uid)
      and public.membership_order_usable(s.order_id,false)
      and exists(select from public.billing_orders o where o.id=s.order_id and o.access_until>now());
    if not found then raise exception 'This invitation is unavailable for this account'; end if;
  end if;
  return jsonb_build_object(
    'owned', coalesce((select jsonb_agg(jsonb_build_object('email',s.email,'accepted',s.member_id is not null,'through',o.access_until) order by s.email)
      from public.family_seats s join public.billing_orders o on o.id=s.order_id
      where o.user_id=uid and o.access_until>now() and public.membership_order_usable(s.order_id,false)),'[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(jsonb_build_object('order',s.order_id,'starts',o.access_from,'through',o.access_until) order by o.access_until)
      from public.family_seats s join public.billing_orders o on o.id=s.order_id
      where s.email=verified_email and s.member_id is null and o.access_until>now() and public.membership_order_usable(s.order_id,false)),'[]'::jsonb)
  );
end $$;

create or replace function public.billing_capture(order_key uuid, payment_key text, paid_paise integer)
returns void language plpgsql security definer set search_path='' as $$
declare
  order_row public.billing_orders;
  starts_at timestamptz;
begin
  select * into strict order_row from public.billing_orders where id=order_key for update;
  if order_row.amount_paise<>paid_paise then raise exception 'Amount mismatch'; end if;
  if order_row.status='paid' then return; end if;
  perform pg_advisory_xact_lock(hashtextextended(order_row.user_id::text,1));
  select greatest(now(), (select ends_at from public.membership_trials where user_id=order_row.user_id),
    max(o.access_until)) into starts_at
  from public.billing_orders o where o.user_id=order_row.user_id and public.membership_order_usable(o.id,false);
  update public.billing_orders set status='paid', paid_at=now(), access_from=starts_at,
    access_until=starts_at+case order_row.term when 'yearly' then interval '1 year' else interval '1 month' end,
    payment_id=payment_key where id=order_key;
end $$;

create function public.membership_begin_order(
  buyer uuid, gateway text, billing_term text, kind text, invite_emails text[],
  use_reward boolean, expected_amount int
)
returns public.billing_orders language plpgsql security definer set search_path='' as $$
declare
  base_amount int;
  amount int;
  emails text[];
  buyer_email text;
  order_row public.billing_orders;
begin
  if not exists (select from public.billing_settings where id and enabled) then raise exception 'Membership checkout is currently closed'; end if;
  if kind not in ('personal','family') or billing_term not in ('monthly','yearly') then raise exception 'Invalid plan'; end if;
  select amount_paise into strict base_amount from public.plus_prices where term=billing_term;
  select lower(email) into strict buyer_email from auth.users where id=buyer;
  select coalesce(array_agg(lower(trim(e))), '{}'::text[]) into emails from unnest(coalesce(invite_emails,'{}'::text[])) e;
  amount := base_amount;
  if kind='family' then
    if billing_term<>'yearly' or use_reward or cardinality(emails) not between 1 and 4
      or exists(select from unnest(emails) e where e is null or e=buyer_email or char_length(e)>254 or e !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$')
      or (select count(distinct e) from unnest(emails) e)<>cardinality(emails)
    then raise exception 'Family needs one to four distinct invitee emails and a yearly payment'; end if;
    amount := amount + cardinality(emails)*34900;
  elsif cardinality(emails)>0 then
    raise exception 'Family emails require a Family plan';
  end if;
  if use_reward then
    if billing_term<>'monthly' then raise exception 'The reward applies to a single Personal monthly payment'; end if;
    if not exists (select from public.membership_trials where user_id=buyer and ends_at<=now()
      and revealed_at is not null and revealed_at+interval '1 month'>now()) then
      raise exception 'This reward is unavailable';
    end if;
    perform pg_advisory_xact_lock(hashtextextended(buyer::text, 892732));
    select * into order_row from public.billing_orders where user_id=buyer and trial_discount;
    if order_row.id is not null then
      if order_row.status<>'pending' or order_row.provider<>gateway then raise exception 'This reward has already been reserved or used'; end if;
      if order_row.amount_paise<>expected_amount then raise exception 'Check the pending discounted order in payment history'; end if;
      return order_row;
    end if;
    amount:=round(amount*0.90);
  end if;
  if expected_amount is distinct from amount then raise exception 'The price changed. Refresh and review the plan again'; end if;
  insert into public.billing_orders(user_id,provider,term,amount_paise,plan_kind,trial_discount)
    values(buyer,gateway,billing_term,amount,kind,use_reward) returning * into order_row;
  insert into public.family_seats(order_id,email) select order_row.id,e from unnest(emails) e;
  return order_row;
end $$;

revoke all on function public.membership_order_usable(uuid,boolean), public.membership_begin_order(uuid,text,text,text,text[],boolean,int)
  from public,anon,authenticated;
grant execute on function public.membership_begin_order(uuid,text,text,text,text[],boolean,int) to service_role;
revoke all on function public.membership_launch(text), public.membership_family(uuid) from public,anon,authenticated;
grant execute on function public.membership_launch(text), public.membership_family(uuid) to authenticated;
revoke all on function public.membership_launch_offer(boolean) from public,anon,authenticated;
grant execute on function public.membership_launch_offer(boolean) to authenticated;

commit;
