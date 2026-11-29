begin;

create or replace function public.membership_launch(action text default 'status')
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  settings public.billing_settings;
  trial public.membership_trials;
  reward_order uuid;
  claimed boolean := false;
  first_purchase boolean;
begin
  if uid is null then raise exception 'Sign-in required'; end if;
  select * into strict settings from public.billing_settings where id;
  select not exists (select from public.billing_orders o where o.user_id=uid and o.status='paid') into first_purchase;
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
  elsif action = 'prompt' and first_purchase then
    update public.membership_trials set reward_prompted_at=now()
      where user_id=uid and settings.enabled and reward_prompted_at is null and revealed_at is null and ends_at<=now();
    claimed := found;
  elsif action = 'reveal' and settings.enabled and first_purchase then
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
    'showRewardPrompt', settings.enabled and first_purchase and coalesce(trial.ends_at<=now() and trial.reward_prompted_at is null and trial.revealed_at is null,false),
    'claimed', claimed,
    'firstMonthOffer', settings.enabled and first_purchase and trial.user_id is null and public.console_plan(uid)='Free',
    'rewardAvailable', settings.enabled and first_purchase and coalesce(trial.ends_at<=now() and trial.revealed_at is null,false),
    'rewardUntil', case when first_purchase then trial.revealed_at+interval '1 month' end, 'rewardOrder', reward_order,
    'rewardUsed', exists(select from public.billing_orders where user_id=uid and trial_discount and status='paid')
  );
end $$;

create or replace function public.membership_begin_order(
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
    perform pg_advisory_xact_lock(hashtextextended(buyer::text,1));
    if exists (select from public.billing_orders where user_id=buyer and status='paid') then
      raise exception 'First purchase offer already used or unavailable';
    end if;
    if exists (select from public.membership_trials where user_id=buyer) and
      not exists (select from public.membership_trials where user_id=buyer and ends_at<=now()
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

commit;
