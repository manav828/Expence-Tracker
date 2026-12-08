begin;

create table public.family_join_links (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  token uuid not null unique default gen_random_uuid(),
  expires_at timestamptz not null default now() + interval '7 days'
);
create table public.family_join_requests (
  owner_id uuid references auth.users(id) on delete cascade,
  applicant_id uuid references auth.users(id) on delete cascade,
  requested_at timestamptz not null default now(),
  primary key(owner_id, applicant_id)
);
alter table public.family_join_links enable row level security;
alter table public.family_join_requests enable row level security;
revoke all on public.family_join_links, public.family_join_requests from public, anon, authenticated;

-- Pass the seat count through existing price validation and renewal accounting.
create function public.membership_begin_family_subscription(
  buyer uuid, gateway text, gateway_mode text, billing_term text,
  extra_seats integer, expected_initial integer, expected_recurring integer
) returns jsonb language plpgsql security definer set search_path='' as $$
declare seats text[];
begin
  if extra_seats is null or extra_seats not between 1 and 4 then
    raise exception 'Choose one to four extra seats';
  end if;
  -- Deterministic reserved addresses allow retries to reuse the same unpaid checkout.
  select array_agg(buyer::text || '-' || n || '@family-seat.invalid')
    into seats from generate_series(1, extra_seats) n;
  return public.membership_begin_subscription(buyer, gateway, gateway_mode,
    billing_term, 'family', seats, false, expected_initial, expected_recurring);
end $$;
revoke all on function public.membership_begin_family_subscription(uuid,text,text,text,integer,integer,integer) from public,anon,authenticated;
grant execute on function public.membership_begin_family_subscription(uuid,text,text,text,integer,integer,integer) to service_role;

create function public.family_invites(
  action text, invite_token uuid default null, person uuid default null,
  seat_email text default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  owner uuid;
  paid public.billing_orders;
  link public.family_join_links;
  available text;
  matched public.family_seats;
  replacement_email text;
begin
  if uid is null or not exists (select 1 from auth.users u where u.id=uid and not coalesce(u.is_anonymous,false)) then
    raise exception 'Sign in to continue';
  end if;
  if action='request' then
    select l.owner_id into owner from public.family_join_links l
      where l.token=invite_token and l.expires_at>now();
    if owner is null then raise exception 'This invitation has expired or is invalid'; end if;
    if owner=uid then raise exception 'This link is for your family members'; end if;
  else owner:=uid;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(owner::text, 143028));
  select o.* into paid from public.billing_orders o
    where o.user_id=owner and o.plan_kind='family' and public.membership_order_usable(o.id,true)
    order by o.access_until desc, o.id limit 1;
  if paid.id is null then
    if action='status' then return jsonb_build_object('active',false); end if;
    raise exception 'An active paid Family plan is required';
  end if;

  -- Renewals copy seats from this subscription. Serialize assignment with capture.
  if action in ('approve','remove') and paid.subscription_id is not null then
    perform 1 from public.billing_subscriptions s
      where s.id=paid.subscription_id for update;
    if not public.membership_order_usable(paid.id,true) then
      raise exception 'An active paid Family plan is required';
    end if;
  end if;

  if action='request' then
    if not exists (select 1 from public.family_join_links l
        where l.owner_id=owner and l.token=invite_token and l.expires_at>now()) then
      raise exception 'This invitation has expired or is invalid';
    end if;
    if exists (select 1 from public.family_seats s where s.order_id=paid.id and s.member_id=uid) then
      return jsonb_build_object('state','member');
    end if;
    insert into public.family_join_requests(owner_id,applicant_id) values(owner,uid)
      on conflict do nothing;
    return jsonb_build_object('state','requested');
  elsif action='link' then
    insert into public.family_join_links(owner_id) values(owner)
      on conflict(owner_id) do update set token=excluded.token,expires_at=excluded.expires_at;
  elsif action='approve' then
    if not exists(select 1 from public.family_join_requests r where r.owner_id=owner and r.applicant_id=person) then
      raise exception 'This request is no longer pending';
    end if;
    if not exists (select 1 from public.family_seats s where s.order_id=paid.id and s.member_id=person) then
      select s.email into available from public.family_seats s
        where s.order_id=paid.id and s.member_id is null and s.email like '%@family-seat.invalid'
        order by s.email limit 1 for update;
      if available is null then raise exception 'No unassigned paid seats'; end if;
      update public.family_seats s set member_id=person
        where s.email=available and (s.order_id=paid.id or s.subscription_id=paid.subscription_id);
    end if;
    delete from public.family_join_requests r where r.owner_id=owner and r.applicant_id=person;
  elsif action='decline' then
    delete from public.family_join_requests r where r.owner_id=owner and r.applicant_id=person;
  elsif action='remove' then
    select s.* into matched from public.family_seats s where s.order_id=paid.id and s.email=seat_email for update;
    if matched.email is null then raise exception 'This seat is no longer available'; end if;
    replacement_email := case when matched.email like '%@family-seat.invalid' then matched.email
      else gen_random_uuid()::text || '@family-seat.invalid' end;
    update public.family_seats s set member_id=null, email=replacement_email
      where s.email=matched.email and (s.order_id=paid.id or s.subscription_id=paid.subscription_id);
    if matched.member_id is not null then
      update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=owner;
    end if;
  elsif action<>'status' then raise exception 'Invalid invitation action';
  end if;

  select * into link from public.family_join_links l where l.owner_id=owner and l.expires_at>now();
  return jsonb_build_object('active',true,'order',paid.id,'subscription',paid.subscription_id,
    'token',link.token,'expiresAt',link.expires_at,
    'seats',coalesce((select jsonb_agg(jsonb_build_object(
        'key',s.email,'assigned',s.member_id is not null,
        'reserved',s.member_id is null and s.email not like '%@family-seat.invalid',
        'name',coalesce(u.raw_user_meta_data->>'full_name',u.raw_user_meta_data->>'name',u.email,u.phone,
          case when s.email not like '%@family-seat.invalid' then s.email end)
      ) order by s.email)
      from public.family_seats s left join auth.users u on u.id=s.member_id where s.order_id=paid.id),'[]'),
    'requests',coalesce((select jsonb_agg(jsonb_build_object('id',r.applicant_id,
       'name',coalesce(u.raw_user_meta_data->>'full_name', u.raw_user_meta_data->>'name',u.email,u.phone,'Family member'),
       'contact',coalesce(u.email,u.phone)) order by r.requested_at)
      from public.family_join_requests r join auth.users u on u.id=r.applicant_id where r.owner_id=owner),'[]'));
end $$;
revoke all on function public.family_invites(text,uuid,uuid,text) from public,anon;
grant execute on function public.family_invites(text,uuid,uuid,text) to authenticated;

create or replace function public.membership_family_paid(accept_order uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  verified_email text;
  accepted_sub uuid;
begin
  if uid is null then raise exception 'Sign-in required'; end if;
  select lower(email) into verified_email from auth.users where id = uid and email_confirmed_at is not null
    and lower(email) not like '%@family-seat.invalid';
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
        where bo.user_id = uid and fs.email not like '%@family-seat.invalid' and bo.access_until > now() and public.membership_order_usable(fs.order_id, false)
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

commit;
