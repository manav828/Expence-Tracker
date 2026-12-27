-- Existing group codes are hexadecimal. Z-prefixed aliases identify the
-- sharing membership without exposing a user ID or trusting URL display text.
create table public.split_invite_aliases (
  code text primary key,
  member_id text unique not null references public.split_members(id) on delete cascade,
  issued_for text not null,
  group_code text not null
);
alter table public.split_invite_aliases enable row level security;
revoke all on public.split_invite_aliases from public, anon, authenticated;

create function public.split_share_code(p_group text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  sender_id text;
  original text;
  candidate text;
begin
  select m.id, g.invite_code into sender_id, original
    from public.split_members m join public.split_groups g on g.id=m.group_id
    where m.group_id=p_group and m.user_id=auth.uid()::text limit 1;
  if sender_id is null then raise exception 'Membership required'; end if;
  for attempt in 1..5 loop
    select 'Z' || string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
      1 + (get_byte(uuid_send(gen_random_uuid()),0) % 32),1),'')
      into candidate from generate_series(1,7);
    if exists(select 1 from public.split_groups where invite_code=candidate) then continue; end if;
    begin
      insert into public.split_invite_aliases as a(code,member_id,issued_for,group_code)
        values(candidate,sender_id,auth.uid()::text,original)
      on conflict(member_id) do update set
        code=case when a.issued_for=excluded.issued_for and a.group_code=excluded.group_code
          then a.code else excluded.code end,
        issued_for=excluded.issued_for, group_code=excluded.group_code
      returning code into candidate;
      return candidate;
    exception when unique_violation then continue;
    end;
  end loop;
  raise exception 'Cannot issue invite';
end; $$;

create function public.split_invite_preview(p_code text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('name',g.name,'creator',g.created_by,
    'inviter',m.name,'id',g.id)
  from public.split_groups g
  left join public.split_invite_aliases a on a.group_code=g.invite_code
    and a.code=upper(trim(p_code))
  left join public.split_members m on m.id=a.member_id and m.group_id=g.id
    and m.user_id=a.issued_for
  where auth.uid() is not null and (g.invite_code=upper(trim(p_code)) or m.id is not null)
  order by (g.invite_code=upper(trim(p_code))) desc limit 1
$$;
revoke all on function public.split_share_code(text), public.split_invite_preview(text) from public, anon;
grant execute on function public.split_share_code(text), public.split_invite_preview(text) to authenticated;

-- Resolve aliases again on submission, including for older clients.
CREATE OR REPLACE FUNCTION public.join_split_group_by_invite(
    p_code TEXT, p_name TEXT, p_phone TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_user_id TEXT := auth.uid()::text;
    v_name TEXT := NULLIF(btrim(p_name), '');
    v_group public.split_groups%ROWTYPE;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Sign in to join a group';
    END IF;
    IF v_name IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Enter a member name';
    END IF;

    SELECT * INTO v_group
    FROM public.split_groups
    WHERE invite_code = upper(btrim(p_code))
       OR (NOT EXISTS (SELECT 1 FROM public.split_groups WHERE invite_code = upper(btrim(p_code)))
           AND EXISTS (
             SELECT 1 FROM public.split_invite_aliases a
             JOIN public.split_members m ON m.id=a.member_id AND m.user_id=a.issued_for
             WHERE a.code=upper(btrim(p_code)) AND a.group_code=split_groups.invite_code
               AND m.group_id=split_groups.id
           ))
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Invalid invite code';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.split_members
        WHERE group_id = v_group.id AND user_id = v_user_id
    ) THEN
        INSERT INTO public.split_members (id, group_id, user_id, name, phone)
        VALUES (gen_random_uuid()::text, v_group.id, v_user_id, v_name, p_phone);
    END IF;

    RETURN to_jsonb(v_group);
END;
$$;
