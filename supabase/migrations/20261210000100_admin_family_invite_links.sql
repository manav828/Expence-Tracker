begin;

alter function public.family_invites(text,uuid,uuid,text) rename to family_invites_paid;
revoke all on function public.family_invites_paid(text,uuid,uuid,text) from public,anon,authenticated;

create function public.family_invites(
  action text, invite_token uuid default null, person uuid default null,
  seat_email text default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  owner uuid := uid;
  grant_id_found uuid;
  link public.family_join_links;
  seat public.admin_family_invitations;
  address text;
  seats jsonb;
  requests jsonb;
  extra_seats constant integer := 4;
begin
  if uid is null or not exists (
    select 1 from auth.users u where u.id=uid and not coalesce(u.is_anonymous,false)
  ) then
    raise exception 'Sign in to continue';
  end if;
  if action='request' then
    select l.owner_id into owner from public.family_join_links l
      where l.token=invite_token and l.expires_at>now();
    if owner is null then raise exception 'This invitation has expired or is invalid'; end if;
    if owner=uid then raise exception 'This link is for your family members'; end if;
  end if;

  perform pg_advisory_xact_lock(hashtextextended(owner::text, 143028));
  if exists (
    select 1 from public.plan_overrides p
    where p.user_id=owner and p.plan='Free' and p.until_at>now()
  ) then
    if action='status' then return jsonb_build_object('active',false); end if;
    raise exception 'An active Family plan is required';
  end if;

  -- Paid seats keep their purchase and renewal accounting.
  if exists (
    select 1 from public.billing_orders o
    where o.user_id=owner and o.plan_kind='family' and public.membership_order_usable(o.id,true)
  ) then
    return public.family_invites_paid(action,invite_token,person,seat_email);
  end if;

  select g.id into grant_id_found from public.admin_family_grants g
    where g.head_id=owner and g.starts_at<=now() and g.ends_at>now()
    for update;
  if grant_id_found is null then
    if action='status' then return jsonb_build_object('active',false); end if;
    raise exception 'An active Family plan is required';
  end if;

  if action='request' then
    if not exists (
      select 1 from public.family_join_links l
      where l.owner_id=owner and l.token=invite_token and l.expires_at>now()
    ) then
      raise exception 'This invitation has expired or is invalid';
    end if;
    if exists (
      select 1 from public.admin_family_invitations i
      where i.grant_id=grant_id_found and i.member_id=uid
    ) then
      return jsonb_build_object('state','member');
    end if;
    insert into public.family_join_requests(owner_id,applicant_id) values(owner,uid)
      on conflict do nothing;
    return jsonb_build_object('state','requested');
  elsif action='link' then
    insert into public.family_join_links(owner_id) values(owner)
      on conflict(owner_id) do update set token=excluded.token,expires_at=excluded.expires_at;
  elsif action='approve' then
    if not exists (
      select 1 from public.family_join_requests r where r.owner_id=owner and r.applicant_id=person
    ) then
      raise exception 'This request is no longer pending';
    end if;
    if not exists (
      select 1 from public.admin_family_invitations i
      where i.grant_id=grant_id_found and i.member_id=person
    ) then
      select lower(u.email) into address from auth.users u
        where u.id=person and u.email_confirmed_at is not null;
      select i.* into seat from public.admin_family_invitations i
        where i.grant_id=grant_id_found and i.email=address for update;
      if seat.id is not null and seat.member_id is null then
        update public.admin_family_invitations set member_id=person where id=seat.id;
      else
        if (select count(*) from public.admin_family_invitations i where i.grant_id=grant_id_found
            and (i.member_id is not null or i.email not like '%@family-seat.invalid')) >= extra_seats then
          raise exception 'No unassigned Family seats';
        end if;
        insert into public.admin_family_invitations(grant_id,email,member_id)
          values(grant_id_found,
            case when seat.id is null and address is not null then address
              else person::text || '@family-seat.invalid' end,
            person);
      end if;
    end if;
    delete from public.family_join_requests r where r.owner_id=owner and r.applicant_id=person;
  elsif action='decline' then
    delete from public.family_join_requests r where r.owner_id=owner and r.applicant_id=person;
  elsif action='remove' then
    delete from public.admin_family_invitations i
      where i.grant_id=grant_id_found and i.id::text=seat_email returning i.* into seat;
    if not found then raise exception 'This seat is no longer available'; end if;
    if seat.member_id is not null then
      update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=owner;
    end if;
  elsif action is distinct from 'status' then
    raise exception 'Invalid invitation action';
  end if;

  select l.* into link from public.family_join_links l where l.owner_id=owner and l.expires_at>now();
  select coalesce(jsonb_agg(jsonb_build_object(
      'key',i.id,'assigned',i.member_id is not null,
      'reserved',i.member_id is null and i.email not like '%@family-seat.invalid',
      'name',coalesce(u.raw_user_meta_data->>'full_name',u.raw_user_meta_data->>'name',u.email,u.phone,
        case when i.email not like '%@family-seat.invalid' then i.email end)
    ) order by i.created_at,i.id),'[]'::jsonb) into seats
    from public.admin_family_invitations i left join auth.users u on u.id=i.member_id
    where i.grant_id=grant_id_found and (i.member_id is not null or i.email not like '%@family-seat.invalid');
  seats := seats || coalesce((
    select jsonb_agg(jsonb_build_object('assigned',false,'reserved',false))
    from generate_series(1,extra_seats-jsonb_array_length(seats))
  ),'[]'::jsonb);
  select coalesce(jsonb_agg(jsonb_build_object(
      'id',r.applicant_id,
      'name',coalesce(u.raw_user_meta_data->>'full_name',u.raw_user_meta_data->>'name',u.email,u.phone,'Family member'),
      'contact',coalesce(u.email,u.phone)
    ) order by r.requested_at),'[]'::jsonb) into requests
    from public.family_join_requests r join auth.users u on u.id=r.applicant_id where r.owner_id=owner;
  return jsonb_build_object('active',true,'order',grant_id_found,'subscription',null,
    'token',link.token,'expiresAt',link.expires_at,'seats',seats,'requests',requests);
end $$;

revoke all on function public.family_invites(text,uuid,uuid,text) from public,anon;
grant execute on function public.family_invites(text,uuid,uuid,text) to authenticated;

notify pgrst, 'reload schema';
commit;
