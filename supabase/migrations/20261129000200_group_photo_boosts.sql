begin;

create table public.photo_boost_allocations (
  user_id uuid primary key references auth.users on delete cascade,
  starts_at timestamptz not null,
  used integer not null check (used between 0 and 5)
);
create table public.group_photo_boosts (
  id uuid primary key default gen_random_uuid(),
  group_id text not null references public.split_groups(id) on delete cascade,
  user_id uuid references auth.users on delete set null,
  ends_at timestamptz not null
);
create index group_photo_boost_expiry on public.group_photo_boosts(group_id, ends_at);
alter table public.photo_boost_allocations enable row level security;
alter table public.group_photo_boosts enable row level security;
revoke all on public.photo_boost_allocations, public.group_photo_boosts from public, anon, authenticated;

create function public.photo_paid_account(uid uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists (select from public.billing_orders o where o.user_id=uid and public.membership_order_usable(o.id,true))
      or exists (select from public.family_seats s where s.member_id=uid and public.membership_order_usable(s.order_id,true))
$$;

create function public.photo_capacity_bytes(album text) returns bigint
language sql stable security definer set search_path='' as $$
  select (case when exists (
      select from public.split_groups g join auth.users u on u.id::text=g.user_id
      where g.id=album and (public.photo_paid_account(u.id)
        or exists(select from public.membership_trials t where t.user_id=u.id and t.ends_at>now()))
    ) then 2 else 1 end + 5*(select count(*) from public.group_photo_boosts b where b.group_id=album and b.ends_at>now()))
    * 1073741824::bigint
$$;

create function public.membership_photo_boost(album text, apply_boost boolean default false) returns jsonb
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
    select from public.split_groups where id=album and user_id=uid::text
    union all
    select from public.split_members where group_id=album and user_id=uid::text
  ) then raise exception 'Join this group to manage photo space'; end if;
  allowed := public.photo_paid_account(uid);
  if allowed then
    select min(o.access_from) into first_coverage from public.billing_orders o
    where o.access_from<=now() and public.membership_order_usable(o.id,false)
      and (o.user_id=uid or exists (select from public.family_seats s where s.order_id=o.id and s.member_id=uid));
    anniversary := first_coverage + make_interval(years => extract(year from age(now(),first_coverage))::int);
  end if;
  if apply_boost then
    if not allowed then raise exception 'An active paid membership is required'; end if;
    perform pg_advisory_xact_lock(hashtextextended(uid::text, 892740));
    perform pg_advisory_xact_lock(hashtextextended(album, 892741));
    insert into public.photo_boost_allocations values (uid,anniversary,0) on conflict(user_id) do nothing;
    update public.photo_boost_allocations set starts_at=anniversary, used=0
      where user_id=uid and starts_at+interval '1 year'<=anniversary;
    update public.photo_boost_allocations set used=used+1 where user_id=uid and used<5;
    if not found then raise exception 'You have used your five included boosts'; end if;
    if exists (select from public.group_photo_boosts where group_id=album and ends_at>now()) then
      raise exception 'This group already has an active boost';
    end if;
    insert into public.group_photo_boosts(group_id,user_id,ends_at) values(album,uid,now()+interval '48 hours');
  end if;
  select * into allocation from public.photo_boost_allocations where user_id=uid;
  return jsonb_build_object(
    'capacityBytes', public.photo_capacity_bytes(album),
    'usedBytes', (select coalesce(sum(file_size_bytes),0) from public.split_group_photos where group_id=album and expires_at>now()),
    'remaining', case when allowed then
      case when allocation.starts_at+interval '1 year'>anniversary then 5-allocation.used else 5 end else 0 end,
    'endsAt', (select max(ends_at) from public.group_photo_boosts where group_id=album and ends_at>now())
  );
end $$;

create function public.enforce_photo_quota() returns trigger
language plpgsql security definer set search_path='' as $$
declare used bigint;
begin
  if not exists (select from public.billing_settings where id and enabled) then return new; end if;
  if new.file_size_bytes is null or new.file_size_bytes<=0 then raise exception 'Invalid photo size'; end if;
  new.created_at := now();
  new.expires_at := now()+interval '48 hours';
  perform pg_advisory_xact_lock(hashtextextended(new.group_id, 892741));
  select coalesce(sum(file_size_bytes),0) into used from public.split_group_photos
    where group_id=new.group_id and expires_at>now();
  if used+new.file_size_bytes>public.photo_capacity_bytes(new.group_id) then
    raise exception 'This photo album is out of space';
  end if;
  return new;
end $$;
create trigger split_photo_quota before insert on public.split_group_photos
  for each row execute function public.enforce_photo_quota();

revoke all on function public.photo_paid_account(uuid), public.photo_capacity_bytes(text),
  public.enforce_photo_quota(), public.membership_photo_boost(text,boolean) from public,anon,authenticated;
grant execute on function public.membership_photo_boost(text,boolean) to authenticated;

commit;
