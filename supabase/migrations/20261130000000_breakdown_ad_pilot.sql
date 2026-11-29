begin;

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
