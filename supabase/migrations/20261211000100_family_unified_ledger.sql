-- Unified zero-duplication Family Finance schema and ledger queries.
-- Personal expenses live once in public.user_expenses; household-native items
-- (transfers, refunds, managed profiles, family bills) live in public.finance_entries;
-- Split group shares read directly from public.split_shares without row copies.
begin;

-- 1. Extend single-source personal expenses table with family visibility & split-link metadata.
alter table public.user_expenses
  add column if not exists family_hidden boolean not null default false,
  add column if not exists split_payment_id text references public.split_expenses(id) on delete set null;

create index if not exists idx_user_expenses_user_created
  on public.user_expenses(user_id, created_at);

create index if not exists idx_user_expenses_split_payment
  on public.user_expenses(user_id, split_payment_id)
  where split_payment_id is not null;

create index if not exists idx_finance_members_household_participating
  on public.finance_members(household, account)
  where participating;

-- 2. Migrate any existing privacy/split flags back onto user_expenses, then remove
--    duplicated personal mirrors & split projections from finance_entries.
do $deduplicate$
declare
  has_uuid_v5 boolean := to_regprocedure('extensions.uuid_generate_v5(uuid,text)') is not null;
begin
  if to_regclass('public.finance_entries') is not null then
    if has_uuid_v5 then
      update public.user_expenses ue
      set
        family_hidden = ue.family_hidden or fe.hidden,
        split_payment_id = coalesce(ue.split_payment_id, fe.split_payment)
      from public.finance_entries fe
      where not fe.deleted
        and fe.kind in ('expense', 'income')
        and fe.author = ue.user_id
        and fe.id = extensions.uuid_generate_v5(
          '6ba7b811-9dad-11d1-80b4-00c04fd430c8'::uuid,
          'expencircle/personal/' || ue.user_id::text || '/' || ue.created_at::text
        );

      delete from public.finance_entries fe
      using public.user_expenses ue
      where fe.kind in ('expense', 'income')
        and fe.author = ue.user_id
        and fe.id = extensions.uuid_generate_v5(
          '6ba7b811-9dad-11d1-80b4-00c04fd430c8'::uuid,
          'expencircle/personal/' || ue.user_id::text || '/' || ue.created_at::text
        );
    end if;

    -- Catch any remaining visible personal mirrors matching exact occurred_at + amount + kind.
    update public.user_expenses ue
    set
      family_hidden = ue.family_hidden or fe.hidden,
      split_payment_id = coalesce(ue.split_payment_id, fe.split_payment)
    from public.finance_entries fe
    where not fe.deleted
      and fe.kind in ('expense', 'income')
      and fe.author = ue.user_id
      and fe.occurred_at = to_timestamp(ue.expense_date / 1000.0)
      and fe.paise = round(ue.amount * 100)::bigint
      and fe.kind = coalesce(ue.type, 'expense');

    delete from public.finance_entries fe
    using public.user_expenses ue
    where fe.kind in ('expense', 'income')
      and fe.author = ue.user_id
      and fe.occurred_at = to_timestamp(ue.expense_date / 1000.0)
      and fe.paise = round(ue.amount * 100)::bigint
      and fe.kind = coalesce(ue.type, 'expense');

    -- Remove soft-deleted tombstones and duplicate split-share projection rows.
    delete from public.finance_entries fe
    where fe.deleted
      or exists (
        select 1 from public.split_shares ss
        where md5('family-split:' || ss.id)::uuid = fe.id
      );
  end if;
end $deduplicate$;

-- 3. Drop legacy duplicate projection triggers and materialized summary tables.
drop trigger if exists family_split_share on public.split_shares;
drop trigger if exists finance_member_claim on public.split_members;
drop trigger if exists finance_split_metadata on public.split_expenses;
drop trigger if exists finance_unlinked on public.finance_entries;
drop trigger if exists finance_daily_ledger on public.finance_entries;

drop function if exists public.finance_reconcile(uuid, date, boolean);
drop function if exists public.finance_reconcile_monthly(uuid, date, boolean);
drop function if exists public.finance_split_change();
drop function if exists public.finance_refresh_shares();
drop function if exists public.finance_restore_unlinked();
drop function if exists public.finance_daily_change();
drop function if exists public.finance_apply_day(public.finance_entries, int);
drop function if exists public.finance_apply(public.finance_entries, int);

drop table if exists public.finance_totals;
drop table if exists public.finance_daily;

-- 4. Eligible household account IDs (owner + paid seats or admin-granted invites).
create or replace function public.finance_household_accounts(
  h uuid,
  is_archive boolean default false
) returns setof uuid
language sql stable security definer set search_path='' as $$
  select h
  union
  select s.member_id
  from public.family_seats s
  where not is_archive
    and s.member_id is not null
    and exists (
      select 1 from public.billing_orders o
      where o.id = s.order_id
        and o.user_id = h
        and o.plan_kind = 'family'
        and public.membership_order_usable(o.id, true)
    )
  union
  select i.member_id
  from public.admin_family_invitations i
  join public.admin_family_grants g on g.id = i.grant_id
  where not is_archive
    and g.head_id = h
    and g.ends_at > now()
    and i.member_id is not null
  union
  select s.member_id
  from public.family_seats s
  where is_archive
    and s.member_id is not null
    and s.order_id = (
      select o.id
      from public.billing_orders o
      where o.user_id = h
        and o.plan_kind = 'family'
        and o.status = 'paid'
        and o.access_until <= now()
        and public.membership_order_usable(o.id, false)
      order by o.access_until desc, o.id desc
      limit 1
    );
$$;

revoke all on function public.finance_household_accounts(uuid, boolean) from public, anon, authenticated;

-- 5. Single normalized household ledger query combining:
--    a) Participating members' personal user_expenses (all past & future)
--    b) Participating members' split_shares
--    c) Household-native finance_entries (transfers, refunds, managed profiles, family bills)
--    All date predicates push directly down to indexed columns.
create or replace function public.family_ledger_items(
  h uuid,
  p_start date default null,
  p_end date default null,
  is_archive boolean default false,
  archive_until timestamptz default null
) returns table (
  id uuid,
  author uuid,
  member uuid,
  recipient uuid,
  day date,
  month date,
  kind text,
  paise bigint,
  category text,
  hidden boolean,
  note text,
  payment_method text,
  receipt_url text,
  occurred_at timestamptz,
  version int,
  source_split boolean,
  source_kind text,
  personal_created_at bigint,
  counts_in_spend boolean
)
language plpgsql stable security definer set search_path='' as $$
declare
  start_ms bigint;
  end_ms bigint;
  start_ts timestamptz;
  end_ts timestamptz;
  start_mon date;
  end_mon date;
begin
  if p_start is not null then
    start_ts := p_start::timestamp at time zone 'Asia/Kolkata';
    start_ms := (extract(epoch from start_ts) * 1000)::bigint;
    start_mon := date_trunc('month', p_start)::date;
  end if;
  if p_end is not null then
    end_ts := (p_end + 1)::timestamp at time zone 'Asia/Kolkata';
    end_ms := (extract(epoch from end_ts) * 1000)::bigint;
    end_mon := date_trunc('month', p_end)::date;
  end if;

  return query
  with active_accounts as (
    select a as account_id from public.finance_household_accounts(h, is_archive) a
  )
  -- a) Personal expenses/income (single source of truth in user_expenses)
  select
    md5('personal-expense:' || ue.id::text)::uuid as id,
    ue.user_id as author,
    fm.id as member,
    null::uuid as recipient,
    case when not ue.family_hidden
      then (to_timestamp(ue.expense_date / 1000.0) at time zone 'Asia/Kolkata')::date
    end as day,
    date_trunc('month', (to_timestamp(ue.expense_date / 1000.0) at time zone 'Asia/Kolkata')::date)::date as month,
    coalesce(ue.type, 'expense')::text as kind,
    round(ue.amount * 100)::bigint as paise,
    case when not ue.family_hidden then nullif(trim(ue.category), '') end as category,
    ue.family_hidden as hidden,
    case when not ue.family_hidden then ue.comment end as note,
    case when not ue.family_hidden then ue.payment_method end as payment_method,
    case when not ue.family_hidden then ue.receipt_url end as receipt_url,
    case when not ue.family_hidden then to_timestamp(ue.expense_date / 1000.0) end as occurred_at,
    greatest(1, least(2147483647, (ue.updated_at / 1000)))::int as version,
    false as source_split,
    'personal'::text as source_kind,
    ue.created_at as personal_created_at,
    (ue.split_payment_id is null) as counts_in_spend
  from public.finance_members fm
  join active_accounts aa on aa.account_id = fm.account
  join public.user_expenses ue on ue.user_id = fm.account
  where fm.household = h
    and fm.participating
    and ue.amount > 0
    and (coalesce(ue.type, 'expense') <> 'income' or fm.shares_income)
    and (start_ms is null or ue.expense_date >= start_ms)
    and (end_ms is null or ue.expense_date < end_ms)
    and (not is_archive or to_timestamp(ue.expense_date / 1000.0) <= archive_until)

  union all

  -- b) Split shares (queried directly without projection copies)
  select
    md5('family-split:' || ss.id)::uuid as id,
    fm.account as author,
    fm.id as member,
    null::uuid as recipient,
    case when not fm.hide_default then (x.created_at at time zone 'Asia/Kolkata')::date end as day,
    date_trunc('month', x.created_at at time zone 'Asia/Kolkata')::date as month,
    'expense'::text as kind,
    round(ss.share_amount * 100)::bigint as paise,
    case when not fm.hide_default then coalesce(nullif(x.category, ''), 'Split expenses') end as category,
    fm.hide_default as hidden,
    null::text as note,
    null::text as payment_method,
    null::text as receipt_url,
    case when not fm.hide_default then x.created_at end as occurred_at,
    1 as version,
    true as source_split,
    'split'::text as source_kind,
    null::bigint as personal_created_at,
    true as counts_in_spend
  from public.finance_members fm
  join active_accounts aa on aa.account_id = fm.account
  join public.split_members sm on sm.user_id = fm.account::text
  join public.split_shares ss on ss.member_id = sm.id
  join public.split_expenses x on x.id = ss.expense_id and x.group_id = sm.group_id
  where fm.household = h
    and fm.participating
    and ss.share_amount > 0
    and (start_ts is null or x.created_at >= start_ts)
    and (end_ts is null or x.created_at < end_ts)
    and (not is_archive or x.created_at <= archive_until)

  union all

  -- c) Household-native rows (transfers, refunds, managed profiles, family bills)
  select
    fe.id,
    fe.author,
    fe.member,
    fe.recipient,
    fe.day,
    fe.month,
    fe.kind,
    fe.paise,
    fe.category,
    fe.hidden,
    fe.note,
    fe.payment_method,
    fe.receipt_url,
    fe.occurred_at,
    fe.version,
    false as source_split,
    'household'::text as source_kind,
    null::bigint as personal_created_at,
    (fe.split_payment is null) as counts_in_spend
  from public.finance_entries fe
  where fe.household = h
    and not fe.deleted
    and (start_mon is null or fe.month >= start_mon)
    and (end_mon is null or fe.month <= end_mon)
    and (p_start is null or fe.hidden or fe.day >= p_start)
    and (p_end is null or fe.hidden or fe.day <= p_end)
    and (not is_archive or coalesce(fe.occurred_at, fe.month::timestamptz) <= archive_until);
end $$;

revoke all on function public.family_ledger_items(uuid, date, date, boolean, timestamptz) from public, anon, authenticated;

-- 6. Realtime revision bump triggers (zero data copied).
create or replace function public.finance_bump_user_households()
returns trigger language plpgsql security definer set search_path='' as $$
declare target_uid uuid;
begin
  target_uid := case when tg_op = 'DELETE' then old.user_id else new.user_id end;
  if target_uid is null then return null; end if;
  update public.finance_households h
    set revision = h.revision + 1, changed_at = clock_timestamp()
    from public.finance_members fm
    where fm.household = h.id
      and fm.account = target_uid
      and fm.participating;
  return null;
end $$;

drop trigger if exists user_expenses_bump_family on public.user_expenses;
create trigger user_expenses_bump_family
  after insert or update or delete on public.user_expenses
  for each row execute function public.finance_bump_user_households();

create or replace function public.finance_bump_split_households()
returns trigger language plpgsql security definer set search_path='' as $$
declare target_member text;
begin
  target_member := case when tg_op = 'DELETE' then old.member_id else new.member_id end;
  if target_member is null then return null; end if;
  update public.finance_households h
    set revision = h.revision + 1, changed_at = clock_timestamp()
    from public.finance_members fm
    join public.split_members sm on sm.user_id = fm.account::text
    where sm.id = target_member
      and fm.household = h.id
      and fm.participating;
  return null;
end $$;

drop trigger if exists split_shares_bump_family on public.split_shares;
create trigger split_shares_bump_family
  after insert or update or delete on public.split_shares
  for each row execute function public.finance_bump_split_households();

revoke all on function public.finance_bump_user_households(), public.finance_bump_split_households() from public, anon, authenticated;

-- 7. Rebuild family_finance_core & family_finance RPCs against the normalized model.
create or replace function public.family_finance_core(action text, h uuid default null, p jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  u uuid := auth.uid();
  me public.finance_members;
  old public.finance_entries;
  e public.finance_entries;
  m date;
  m_end date;
  v int;
  chosen uuid;
  op uuid;
  n bigint;
  target text;
  scope text;
  member_list jsonb;
  is_active_owner boolean;
  is_archive boolean := false;
  archive_until timestamptz;
  household_only boolean;
begin
  if u is null then raise exception 'Sign in required'; end if;

  if action = 'discover' then
    return coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', owner,
        'joined', coalesce(fm.participating, false),
        'readOnly', archive,
        'label', coalesce(au.raw_user_meta_data->>'full_name', split_part(au.email, '@', 1), 'Family'),
        'income', fm.shares_income,
        'hidden', fm.hide_default,
        'member', fm.id,
        'joinedAt', fm.joined_at
      ))
      from (
        select o as owner, false as archive from public.finance_owners() o
        union all
        select o, true from public.finance_archives() o
      ) accessible
      join auth.users au on au.id = owner
      left join public.finance_members fm on fm.household = owner and fm.account = u
    ), '[]');
  end if;

  is_active_owner := h is not null and exists(select 1 from public.finance_owners() owner where owner = h);
  if not is_active_owner then
    if h is not null
       and action in ('summary', 'activity', 'period', 'individual_members', 'individual_period', 'bills', 'groups')
       and exists(select 1 from public.finance_archives() a where a = h) then
      is_archive := true;
      select latest.access_until into archive_until
      from public.billing_orders latest
      where latest.user_id = h
        and latest.plan_kind = 'family'
        and latest.status = 'paid'
      order by latest.access_until desc, latest.id desc
      limit 1;
    else
      raise exception 'Family access unavailable';
    end if;
  end if;

  if action = 'join' then
    insert into public.finance_households(id) values(h) on conflict do nothing;
    update public.finance_members fm
    set account = u,
        guardian = null,
        link_email = null,
        joined_at = now(),
        participating = true,
        shares_income = coalesce((p->>'income')::boolean, false),
        hide_default = coalesce((p->>'hidden')::boolean, false)
    where fm.household = h
      and fm.account is null
      and fm.link_email = (select lower(email) from auth.users where id = u and email_confirmed_at is not null)
      and not exists(select from public.finance_members existing where existing.household = h and existing.account = u);

    insert into public.finance_members(household, account, label, shares_income, hide_default)
    values(
      h, u,
      left(coalesce(nullif(trim(p->>'label'), ''), 'Member'), 60),
      coalesce((p->>'income')::boolean, false),
      coalesce((p->>'hidden')::boolean, false)
    )
    on conflict(household, account) do update
      set participating = true,
          joined_at = now(),
          label = case
            when nullif(trim(p->>'label'), '') is not null
              then left(trim(p->>'label'), 60)
            else finance_members.label
          end,
          shares_income = excluded.shares_income,
          hide_default = excluded.hide_default
      where not finance_members.participating;

    update public.finance_households set revision = revision + 1, changed_at = clock_timestamp() where id = h;
    return 'true';
  end if;

  select * into strict me from public.finance_members where household = h and account = u and participating;
  m := date_trunc('month', coalesce((p->>'month')::date, (now() at time zone 'Asia/Kolkata')::date))::date;
  m_end := (m + interval '1 month' - interval '1 day')::date;

  if action = 'own' then
    return (
      select jsonb_build_object('hidden', fe.hidden, 'version', fe.version)
      from public.finance_entries fe
      where fe.household = h and fe.author = u and fe.id = (p->>'id')::uuid
      union all
      select jsonb_build_object('hidden', item.hidden, 'version', item.version)
      from public.family_ledger_items(h, null, null, is_archive, archive_until) item
      where item.author = u and item.id = (p->>'id')::uuid
      limit 1
    );
  end if;

  if action = 'summary' then
    with seats as (
      select a as account_id from public.finance_household_accounts(h, is_archive) a
    )
    select jsonb_agg(jsonb_build_object(
      'id', fm.id,
      'name', fm.label,
      'managed', fm.guardian is not null,
      'mine', fm.guardian = u,
      'active', fm.participating and (fm.account is null or fm.account in (select account_id from seats)),
      'sharesIncome', fm.shares_income,
      'manager', fm.manager,
      'account', fm.account
    ) order by fm.label, fm.id)
    into member_list
    from public.finance_members fm
    where fm.household = h;

    return (
      with month_items as materialized (
        select *
        from public.family_ledger_items(h, m, m_end, is_archive, archive_until)
        where counts_in_spend
      ),
      month_transfers as (
        select fe.member, fe.recipient, fe.paise
        from public.finance_entries fe
        where fe.household = h and not fe.deleted and fe.kind = 'transfer' and fe.month = m
          and (not is_archive or coalesce(fe.occurred_at, fe.month::timestamptz) <= archive_until)
      )
      select jsonb_build_object(
        'revision', (select revision from public.finance_households where id = h),
        'updated', (select changed_at from public.finance_households where id = h),
        'members', (select jsonb_agg(fm - 'sharesIncome') from jsonb_array_elements(coalesce(member_list, '[]'::jsonb)) fm),
        'owner', u = h,
        'manager', u = h or me.manager,
        'me', me.id,
        'seats', (
          select 1 + count(distinct email) from (
            select s.email from public.family_seats s join public.billing_orders o on o.id = s.order_id
            where o.user_id = h and public.membership_order_usable(o.id, not is_archive)
            union
            select i.email from public.admin_family_invitations i join public.admin_family_grants g on g.id = i.grant_id
            where g.head_id = h and (is_archive or g.ends_at > now())
          ) seat_emails
        ),
        'incomeMembers', (select count(*) from jsonb_array_elements(coalesce(member_list, '[]'::jsonb)) fm where fm->>'sharesIncome' = 'true' and fm->>'active' = 'true'),
        'received', coalesce((select sum(t.paise) from month_transfers t where t.recipient = me.id), 0),
        'sent', coalesce((select sum(t.paise) from month_transfers t where t.member = me.id), 0),
        'spent', coalesce((
          select sum(case when mi.kind = 'refund' then -mi.paise else mi.paise end)
          from month_items mi
          where mi.kind in ('expense', 'refund')
        ), 0),
        'income', coalesce((
          select sum(mi.paise)
          from month_items mi
          where mi.kind = 'income'
        ), 0),
        'categories', coalesce((
          select jsonb_agg(to_jsonb(k) order by amount desc) from (
            select
              case when mi.hidden then 'Private spending' else coalesce(mi.category, '') end as label,
              mi.hidden,
              sum(case when mi.kind = 'refund' then -mi.paise else mi.paise end) as amount
            from month_items mi
            where mi.kind in ('expense', 'refund')
            group by 1, 2
            having sum(case when mi.kind = 'refund' then -mi.paise else mi.paise end) <> 0
            order by mi.hidden desc, amount desc
            limit 5
          ) k
        ), '[]'),
        'budgets', coalesce((
          select jsonb_agg(to_jsonb(b)) from (
            select
              fb.scope,
              fb.target,
              fb.paise,
              coalesce((
                select sum(case when mi.kind = 'refund' then -mi.paise else mi.paise end)
                from month_items mi
                where mi.kind in ('expense', 'refund')
                  and (
                    fb.scope = 'household'
                    or (fb.scope = 'category' and not mi.hidden and coalesce(mi.category, '') = fb.target)
                    or (fb.scope = 'member' and mi.member::text = fb.target and (not mi.hidden or mi.member = me.id))
                  )
              ), 0) as used
            from public.finance_budgets fb
            where fb.household = h and fb.month = m
          ) b
        ), '[]')
      )
    );
  end if;

  if action = 'split_matches' then
    return coalesce((
      select jsonb_agg(to_jsonb(a)) from (
        select x.id, x.title, (x.created_at at time zone 'Asia/Kolkata')::date as day
        from public.split_members sm
        join public.split_expenses x on x.paid_by_member_id = sm.id and x.group_id = sm.group_id
        where sm.user_id = u::text
          and round(x.total_amount * 100) = (p->>'paise')::bigint
          and x.created_at >= ((p->>'day')::date - 2)::timestamp at time zone 'Asia/Kolkata'
          and x.created_at < ((p->>'day')::date + 3)::timestamp at time zone 'Asia/Kolkata'
        order by x.created_at desc
        limit 5
      ) a
    ), '[]');
  end if;

  if action = 'matches' then
    return coalesce((
      select jsonb_agg(to_jsonb(a)) from (
        select fe.id, fe.day, fe.member, fe.recipient, fe.paise, fe.kind, fe.category
        from public.finance_entries fe
        where fe.household = h
          and not fe.deleted
          and not fe.hidden
          and fe.month = m
          and fe.paise = (p->>'paise')::bigint
          and fe.day between (p->>'day')::date - 2 and (p->>'day')::date + 2
          and fe.kind = 'transfer'
          and (case when p->>'direction' = 'income' then fe.recipient = me.id else fe.member = me.id end)
        order by fe.day desc
        limit 5
      ) a
    ), '[]');
  end if;

  if action = 'activity' then
    return coalesce((
      select jsonb_agg(to_jsonb(a) order by day desc, id desc) from (
        select item.id, item.day, item.member, item.kind, item.paise, item.category, item.recipient, item.version
        from public.family_ledger_items(h, m, m_end, is_archive, archive_until) item
        where item.counts_in_spend
          and not item.hidden
          and (p->>'cursor' is null or (item.day, item.id) < ((p->>'day')::date, (p->>'cursor')::uuid))
        order by item.day desc, item.id desc
        limit 25
      ) a
    ), '[]');
  end if;

  perform 1 from public.finance_households where id = h for update;

  if action = 'preferences' then
    update public.finance_members
    set shares_income = (p->>'income')::boolean,
        hide_default = (p->>'hidden')::boolean
    where id = me.id;
  elsif action = 'leave' then
    update public.finance_members
    set participating = false, manager = false, shares_income = false
    where id = me.id;
  elsif action = 'link' and (h = u or me.manager) then
    update public.finance_members
    set link_email = lower(trim(p->>'email'))
    where household = h and id = (p->>'member')::uuid and guardian = u and account is null;
    if not found then raise exception 'Choose your managed member'; end if;
  elsif action = 'dependant' and (me.manager or h = u) then
    insert into public.finance_members(household, label, guardian)
    values(h, left(nullif(trim(p->>'label'), ''), 60), u);
  elsif action = 'manager' and h = u then
    update public.finance_members
    set manager = (p->>'enabled')::boolean
    where household = h and id = (p->>'member')::uuid and account is not null;
  elsif action = 'budget' and (me.manager or h = u) then
    scope := p->>'scope';
    target := coalesce(p->>'target', '');
    n := (p->>'paise')::bigint;
    if (scope = 'member' and not exists(select from public.finance_members where household = h and id = target::uuid))
       or (scope = 'category' and trim(target) = '')
       or (scope = 'household' and target <> '') then
      raise exception 'Invalid budget target';
    end if;
    insert into public.finance_budgets values(h, m, scope, target, n)
    on conflict on constraint finance_budgets_pkey do update set paise = excluded.paise;
  elsif action in ('save', 'delete') then
    op := (p->>'operation')::uuid;
    select result into v from public.finance_operations where household = h and actor = u and operation = op;
    if found then return to_jsonb(v); end if;

    chosen := (p->>'id')::uuid;
    select * into old from public.finance_entries where household = h and id = chosen;
    if old.author is not null and old.author <> u then
      raise exception 'Only the author can change this entry';
    end if;
    if coalesce(old.version, 0) is distinct from (p->>'version')::int then
      raise exception 'Family entry changed. Refresh before editing.';
    end if;

    -- Prevent duplicate copies of personal expenses from older clients: personal
    -- transactions belong in user_expenses; finance_entries holds only
    -- transfers, refunds, dependant profiles, and family bills.
    household_only := coalesce((p->>'household_only')::boolean, false)
      or p->>'kind' in ('transfer', 'refund')
      or (coalesce((p->>'member')::uuid, me.id) <> me.id)
      or old.id is not null;
    if action = 'save' and not household_only then
      insert into public.finance_operations values(h, u, op, 0) on conflict do nothing;
      return '0';
    end if;
    if action = 'delete' then
      if old.id is null then
        insert into public.finance_operations values(h, u, op, 0) on conflict do nothing;
        return '0';
      end if;
      e := old;
      e.deleted := true;
    else
      e.household := h;
      e.author := u;
      e.id := chosen;
      e.member := coalesce((p->>'member')::uuid, me.id);
      if e.member <> me.id and not exists(
        select from public.finance_members fm where fm.household = h and fm.id = e.member and fm.guardian = u
      ) then
        raise exception 'Member not managed by you';
      end if;
      e.split_payment := case when p ? 'splitPayment' then p->>'splitPayment' else old.split_payment end;
      if e.split_payment is not null and not exists(
        select from public.split_expenses x
        join public.split_members sm on sm.id = x.paid_by_member_id and sm.group_id = x.group_id
        where x.id = e.split_payment
          and sm.user_id = u::text
          and round(x.total_amount * 100) = (p->>'paise')::bigint
          and p->>'kind' = 'expense'
      ) then
        raise exception 'Split payment does not match';
      end if;
      e.kind := p->>'kind';
      e.hidden := coalesce((p->>'hidden')::boolean, me.hide_default);
      if e.kind = 'income' and not me.shares_income then
        raise exception 'Income sharing disabled';
      end if;
      e.paise := (p->>'paise')::bigint;
      e.month := m;
      e.deleted := false;
      if e.kind = 'transfer' then
        e.hidden := false;
        e.recipient := (p->>'recipient')::uuid;
        if e.recipient is null or e.recipient = e.member or not exists(
          select from public.finance_members fm where fm.id = e.recipient and fm.household = h and fm.participating
        ) then
          raise exception 'Choose a different recipient';
        end if;
      end if;
      if not e.hidden then
        e.day := (p->>'day')::date;
        e.category := left(nullif(trim(p->>'category'), ''), 100);
        if e.day is null or date_trunc('month', e.day)::date <> m then
          raise exception 'Invalid month';
        end if;
      else
        e.day := null;
        e.category := null;
      end if;
    end if;

    e.version := coalesce(old.version, 0) + 1;
    insert into public.finance_entries select e.*
    on conflict on constraint finance_entries_pkey do update set
      member = excluded.member,
      kind = excluded.kind,
      paise = excluded.paise,
      month = excluded.month,
      day = excluded.day,
      category = excluded.category,
      hidden = excluded.hidden,
      split_payment = excluded.split_payment,
      recipient = excluded.recipient,
      deleted = excluded.deleted,
      version = excluded.version;

    insert into public.finance_operations values(h, u, op, e.version);
  else
    raise exception 'Action unavailable';
  end if;

  update public.finance_households set revision = revision + 1, changed_at = clock_timestamp() where id = h;
  return coalesce(to_jsonb(e.version), 'true');
end $$;

revoke all on function public.family_finance_core(text, uuid, jsonb) from public, anon, authenticated;

-- 8. Outer RPC handling period, individual views, bills, groups, and budgets.
create or replace function public.family_finance(action text, h uuid default null, p jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  me public.finance_members;
  target public.finance_members;
  bill public.finance_bills;
  summary jsonb;
  result jsonb;
  start_day date;
  end_day date;
  priv_start date;
  priv_end date;
  cutoff date;
  eid uuid;
  row_id uuid;
  updated jsonb;
  ledger_rows jsonb;
  records jsonb;
  is_archive boolean := false;
  archive_until timestamptz;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;

  if h is not null and not exists(select 1 from public.finance_owners() owner where owner = h) then
    if exists(select 1 from public.finance_archives() a where a = h) then
      is_archive := true;
      select latest.access_until into archive_until
      from public.billing_orders latest
      where latest.user_id = h
        and latest.plan_kind = 'family'
        and latest.status = 'paid'
      order by latest.access_until desc, latest.id desc
      limit 1;
    end if;
  end if;

  if action not in (
    'period', 'bills', 'bill_save', 'bill_delete', 'bill_pay', 'budget_delete',
    'groups', 'group_link', 'individual_settings', 'individual_members', 'individual_period'
  ) then
    result := public.family_finance_core(action, h, p);
    if action in ('leave', 'join') then
      update public.finance_members
      set individual_view_enabled = false, individual_view_from = null
      where household = h and account = auth.uid();
    end if;
    return result;
  end if;

  summary := public.family_finance_core('summary', h, p);
  select * into strict me from public.finance_members where household = h and account = auth.uid() and participating;

  if action = 'individual_settings' then
    if is_archive or not exists(select 1 from public.finance_owners() owner where owner = h) then
      raise exception 'Family history is read only';
    end if;
    if not (p ? 'enabled') or jsonb_typeof(p->'enabled') <> 'boolean' then
      raise exception 'Invalid sharing preference';
    end if;
    if (p->>'enabled')::boolean and coalesce(p->>'history', '') not in ('from_today', 'available_history') then
      raise exception 'Choose a sharing period';
    end if;
    update public.finance_members
    set individual_view_enabled = (p->>'enabled')::boolean,
        individual_view_from = case
          when not (p->>'enabled')::boolean then null
          when p->>'history' = 'from_today' then
            case
              when individual_view_enabled and individual_view_from is not null then individual_view_from
              else (now() at time zone 'Asia/Kolkata')::date
            end
          else null
        end
    where household = h and id = me.id and account = auth.uid();
    update public.finance_households set revision = revision + 1, changed_at = clock_timestamp() where id = h;
    return jsonb_build_object('enabled', (p->>'enabled')::boolean);
  end if;

  if action = 'individual_members' then
    return coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', m.id,
        'name', m.label,
        'enabled', m.individual_view_enabled,
        'from', m.individual_view_from,
        'mine', m.id = me.id,
        'avatar', coalesce(u.raw_user_meta_data->>'avatar_url', u.raw_user_meta_data->>'picture')
      ) order by m.label, m.id)
      from public.finance_members m
      left join auth.users u on u.id = m.account
      where m.household = h and m.participating
    ), '[]'::jsonb);
  end if;

  if action = 'individual_period' then
    select * into target from public.finance_members
    where household = h and id = (p->>'member')::uuid and participating and account is not null;
    if target.id is null or target.id = me.id or not target.individual_view_enabled then
      raise exception 'Member view unavailable';
    end if;
    start_day := (p->>'start')::date;
    end_day := (p->>'end')::date;
    if start_day is null or end_day is null or end_day < start_day or end_day > start_day + interval '25 years' then
      raise exception 'Invalid date range';
    end if;
    cutoff := greatest(start_day, coalesce(target.individual_view_from, '-infinity'::date));
    records := coalesce((
      select jsonb_agg(to_jsonb(a) order by day desc, id desc) from (
        select
          item.id, item.author, item.member, item.recipient, item.day, item.kind, item.paise,
          item.category, item.note, item.payment_method, item.receipt_url, item.occurred_at,
          item.version, item.source_split, item.source_kind, item.personal_created_at
        from public.family_ledger_items(h, cutoff, end_day, is_archive, archive_until) item
        where item.member = target.id
          and item.counts_in_spend
          and not item.hidden
          and item.day between cutoff and end_day
          and (p->>'cursor' is null or (item.day, item.id) < ((p->>'cursor_day')::date, (p->>'cursor')::uuid))
        order by item.day desc, item.id desc
        limit 25
      ) a
    ), '[]'::jsonb);
    if coalesce((p->>'ledger_only')::boolean, false) then
      return jsonb_build_object('ledger', records);
    end if;
    result := jsonb_build_object('members', summary->'members', 'me', summary->'me', 'manager', false, 'owner', false, 'budgets', '[]'::jsonb);
    return jsonb_build_object(
      'summary', result,
      'daily', coalesce((
        select jsonb_agg(to_jsonb(a)) from (
          select
            item.day,
            case when item.kind = 'refund' then 'expense' else item.kind end as kind,
            coalesce(item.category, '') as category,
            sum(case when item.kind = 'refund' then -item.paise else item.paise end) as paise,
            count(*) as quantity
          from public.family_ledger_items(h, cutoff, end_day, is_archive, archive_until) item
          where item.member = target.id
            and item.counts_in_spend
            and not item.hidden
            and item.kind in ('expense', 'refund', 'income')
            and item.day between cutoff and end_day
          group by item.day, case when item.kind = 'refund' then 'expense' else item.kind end, coalesce(item.category, '')
          having count(*) > 0
        ) a
      ), '[]'::jsonb),
      'private', '[]'::jsonb,
      'ledger', records
    );
  end if;

  if action = 'period' then
    start_day := (p->>'start')::date;
    end_day := (p->>'end')::date;
    if start_day is null or end_day is null or end_day < start_day or end_day > start_day + interval '25 years' then
      raise exception 'Invalid date range';
    end if;
    ledger_rows := coalesce((
      select jsonb_agg(to_jsonb(a) order by day desc, id desc) from (
        select
          item.id, item.author, item.member, item.recipient, item.day, item.kind, item.paise,
          item.category, item.note, item.payment_method, item.receipt_url, item.occurred_at,
          item.version, item.source_split, item.source_kind, item.personal_created_at
        from public.family_ledger_items(h, start_day, end_day, is_archive, archive_until) item
        where item.counts_in_spend
          and not item.hidden
          and item.day between start_day and end_day
          and (p->>'cursor' is null or (item.day, item.id) < ((p->>'cursor_day')::date, (p->>'cursor')::uuid))
        order by item.day desc, item.id desc
        limit 25
      ) a
    ), '[]');
    if coalesce((p->>'ledger_only')::boolean, false) then
      return jsonb_build_object('ledger', ledger_rows);
    end if;

    priv_start := date_trunc('month', start_day)::date;
    priv_end := (date_trunc('month', end_day) + interval '1 month' - interval '1 day')::date;

    return jsonb_build_object(
      'summary', summary,
      'daily', coalesce((
        select jsonb_agg(to_jsonb(a)) from (
          select
            item.day,
            case when item.kind = 'refund' then 'expense' else item.kind end as kind,
            coalesce(item.category, '') as category,
            sum(case when item.kind = 'refund' then -item.paise else item.paise end) as paise,
            count(*) as quantity
          from public.family_ledger_items(h, start_day, end_day, is_archive, archive_until) item
          where item.counts_in_spend
            and not item.hidden
            and item.kind in ('expense', 'refund', 'income')
            and item.day between start_day and end_day
          group by item.day, case when item.kind = 'refund' then 'expense' else item.kind end, coalesce(item.category, '')
          having count(*) > 0
        ) a
      ), '[]'),
      'private', coalesce((
        select jsonb_agg(to_jsonb(a)) from (
          select
            item.month,
            case when item.kind = 'refund' then 'expense' else item.kind end as kind,
            sum(case when item.kind = 'refund' then -item.paise else item.paise end) as paise
          from public.family_ledger_items(h, priv_start, priv_end, is_archive, archive_until) item
          where item.counts_in_spend
            and item.hidden
            and item.kind in ('expense', 'refund', 'income')
            and item.month >= priv_start
            and item.month <= end_day
          group by item.month, case when item.kind = 'refund' then 'expense' else item.kind end
          having sum(case when item.kind = 'refund' then -item.paise else item.paise end) <> 0
        ) a
      ), '[]'),
      'ledger', ledger_rows
    );
  end if;

  if action = 'bills' then
    return coalesce((
      select jsonb_agg(payload || jsonb_build_object('author', author))
      from public.finance_bills
      where household = h
    ), '[]');
  end if;

  if action = 'groups' then
    return coalesce((
      select jsonb_agg(f.group_id)
      from public.finance_groups f
      where f.household = h
        and exists(select from public.split_members sm where sm.group_id = f.group_id and sm.user_id = auth.uid()::text)
    ), '[]');
  end if;

  if is_archive or not exists(select from public.finance_owners() o where o = h) then
    raise exception 'Family history is read only';
  end if;

  perform 1 from public.finance_households where id = h for update;

  if action = 'group_link' then
    if not exists(select from public.split_groups g where g.id = p->>'group_id' and g.user_id = auth.uid()::text) then
      raise exception 'Only the group owner can link this group';
    end if;
    insert into public.finance_groups values(h, p->>'group_id') on conflict do nothing;
  elsif action = 'budget_delete' then
    if not (me.manager or h = auth.uid()) then raise exception 'Family manager required'; end if;
    delete from public.finance_budgets
    where household = h
      and month = date_trunc('month', (p->>'month')::date)::date
      and scope = coalesce(p->>'scope', 'category')
      and target = coalesce(p->>'target', p->>'category');
  elsif action in ('bill_save', 'bill_delete', 'bill_pay') then
    row_id := (p->>'id')::uuid;
    select * into bill from public.finance_bills where household = h and id = row_id for update;
    if action = 'bill_pay' then
      eid := md5('family-bill:' || h || row_id || (p->>'occurrence'))::uuid;
      if exists(select from public.finance_entries where household = h and id = eid) then
        return bill.payload;
      end if;
    end if;
    if bill.id is not null and bill.author <> auth.uid() and not me.manager and h <> auth.uid() and action <> 'bill_pay' then
      raise exception 'Only the author or manager can change this bill';
    end if;
    if coalesce((bill.payload->>'updated_at')::bigint, 0) <> coalesce((p->>'version')::bigint, 0) then
      raise exception 'Bill changed. Refresh before editing.';
    end if;
    if action = 'bill_delete' then
      delete from public.finance_bills where household = h and id = row_id;
    elsif action = 'bill_save' then
      updated := p->'bill';
      if coalesce(updated->>'id', '') <> row_id::text
         or coalesce((updated->>'amount')::numeric, 0) <= 0
         or (updated->>'amount')::numeric > 9999999999.99
         or coalesce(trim(updated->>'title'), '') = ''
         or updated->>'next_due_date' is null
         or coalesce(updated->>'frequency', '') not in ('one_time', 'weekly', 'monthly', 'quarterly', 'yearly', 'custom_days')
         or updated->>'split_group_id' is not null then
        raise exception 'Invalid family bill';
      end if;
      insert into public.finance_bills values(h, row_id, auth.uid(), updated)
      on conflict(household, id) do update set payload = excluded.payload;
    else
      if bill.id is null or bill.payload->>'next_due_date' <> p->>'occurrence' then
        raise exception 'Bill occurrence changed';
      end if;
      perform public.family_finance_core('save', h, jsonb_build_object(
        'household_only', true,
        'id', eid, 'operation', eid, 'version', 0,
        'month', p->>'day', 'day', p->>'day',
        'kind', 'expense',
        'paise', round((bill.payload->>'amount')::numeric * 100),
        'category', bill.payload->>'category',
        'hidden', me.hide_default
      ));
      update public.finance_entries
      set note = case when not hidden then 'Paid bill: ' || left(bill.payload->>'title', 100) end,
          payment_method = case when not hidden then left(coalesce(p->>'payment_method', bill.payload->>'payment_method'), 60) end,
          occurred_at = case when not hidden then (p->>'occurred_at')::timestamptz end
      where household = h and id = eid;

      updated := p->'bill';
      if updated->>'id' <> row_id::text
         or (updated - array['last_paid_date', 'next_due_date', 'is_completed', 'updated_at'])
            is distinct from (bill.payload - array['last_paid_date', 'next_due_date', 'is_completed', 'updated_at']) then
        raise exception 'Invalid bill payment update';
      end if;
      update public.finance_bills set payload = updated where household = h and id = row_id;
    end if;
  else
    raise exception 'Unknown family action';
  end if;

  update public.finance_households set revision = revision + 1, changed_at = clock_timestamp() where id = h;
  return coalesce(updated, 'true');
end $$;

revoke all on function public.family_finance(text, uuid, jsonb) from public, anon, authenticated;
grant execute on function public.family_finance(text, uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';
commit;
