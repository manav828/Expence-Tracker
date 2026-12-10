begin;

-- Return the signed-in user's actual access windows, including deferred purchases.
create function public.membership_access_period()
returns jsonb language sql stable security definer set search_path = '' as $$
  with account as (
    select auth.uid() as uid, now() as at
  ), owned_orders as (
    select o.id, o.plan_kind, o.term, o.access_from, o.access_until, o.subscription_id
    from public.billing_orders o join account a on a.uid = o.user_id
    where o.status = 'paid' and o.access_until > a.at
    union
    select o.id, o.plan_kind, o.term, o.access_from, o.access_until, o.subscription_id
    from account a join public.family_seats s on s.member_id = a.uid
    join public.billing_orders o on o.id = s.order_id
    where o.status = 'paid' and o.access_until > a.at
  ), periods as (
    select o.plan_kind as kind, o.term,
      case when o.subscription_id is null then 'one_time' else 'subscription' end as source,
      o.access_from as starts_at, o.access_until as ends_at,
      case when o.plan_kind = 'family' then 1 else 3 end as priority
    from owned_orders o where public.membership_order_usable(o.id, false)
    union all
    select 'family', null, 'grant', g.starts_at, g.ends_at, 2
    from account a join public.admin_family_grants g on
      g.head_id = a.uid or exists (
        select 1 from public.admin_family_invitations i
        where i.grant_id = g.id and i.member_id = a.uid
      )
    where g.ends_at > a.at
    union all
    select 'personal', null, 'trial', t.starts_at, t.ends_at, 4
    from account a join public.membership_trials t on t.user_id = a.uid
    where t.ends_at > a.at
    union all
    select 'personal', null, 'grant', null, p.until_at, 5
    from account a join public.plan_overrides p on p.user_id = a.uid
    where p.plan = 'Plus' and p.until_at > a.at
  ), labelled as (
    select p.*, jsonb_build_object(
      'kind', p.kind, 'term', p.term, 'source', p.source,
      'startsAt', p.starts_at, 'endsAt', p.ends_at
    ) as detail from periods p
  )
  select jsonb_build_object(
    'current', case when public.console_plan(a.uid) = 'Plus' then (
      select p.detail from labelled p
      where p.starts_at is null or p.starts_at <= a.at
      order by p.priority, p.ends_at desc, p.starts_at desc nulls last limit 1
    ) end,
    'upcoming', (
      select p.detail from labelled p
      where p.source in ('one_time', 'subscription') and p.starts_at > a.at
        and not exists (
          select 1 from public.plan_overrides o
          where o.user_id = a.uid and o.plan = 'Free' and o.until_at > p.starts_at
        )
      order by p.starts_at, p.priority, p.ends_at desc limit 1
    )
  ) from account a where a.uid is not null
$$;

revoke all on function public.membership_access_period() from public, anon, authenticated;
grant execute on function public.membership_access_period() to authenticated;

notify pgrst, 'reload schema';
commit;
