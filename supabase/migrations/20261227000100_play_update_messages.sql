-- Requires the existing ExpenCircle owner console (console_owner, console_audit).
begin;

create table if not exists public.play_update_messages (
  version_code integer primary key check (version_code between 1 and 2100000000),
  version_name text not null check (length(btrim(version_name)) between 1 and 30),
  title text not null check (length(btrim(title)) between 1 and 60),
  message text not null check (length(btrim(message)) between 1 and 240),
  mode text not null default 'flexible' check (mode in ('flexible','immediate')),
  illustration text not null default 'rocket' check (illustration in ('rocket','none')),
  active boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.play_update_messages enable row level security;
revoke all on public.play_update_messages from public, anon, authenticated;

-- No draft copy is exposed. A missing row uses the app fallback.
create or replace function public.play_update_message(p_code integer)
returns jsonb language sql stable security definer set search_path='' as $$
  select case when active then to_jsonb(m) - 'updated_at'
              else jsonb_build_object('active',false) end
    from public.play_update_messages m where version_code=p_code;
$$;

create or replace function public.console_play_updates()
returns setof public.play_update_messages
language plpgsql stable security definer set search_path='' as $$
begin
  if public.console_owner() is not true then raise exception 'Owner access required'; end if;
  return query select * from public.play_update_messages order by version_code desc;
end $$;

create or replace function public.console_save_play_update(
  p_code integer, p_version text, p_title text, p_message text,
  p_mode text, p_illustration text, p_active boolean
) returns void language plpgsql security definer set search_path='' as $$
begin
  if public.console_owner() is not true then raise exception 'Owner access required'; end if;
  insert into public.play_update_messages
    (version_code,version_name,title,message,mode,illustration,active)
  values (p_code,btrim(p_version),btrim(p_title),btrim(p_message),p_mode,p_illustration,p_active)
  on conflict (version_code) do update set
    version_name=excluded.version_name,title=excluded.title,message=excluded.message,
    mode=excluded.mode,illustration=excluded.illustration,active=excluded.active,updated_at=now();
  insert into public.console_audit(actor,action,target,reason,details)
  values(auth.uid(),'play_update',p_code::text,'Android update message',
         jsonb_build_object('version',p_version,'active',p_active,'mode',p_mode));
end $$;

revoke all on function public.play_update_message(integer),
  public.console_play_updates(),
  public.console_save_play_update(integer,text,text,text,text,text,boolean)
  from public,anon,authenticated;
grant execute on function public.play_update_message(integer) to anon,authenticated;
grant execute on function public.console_play_updates(),
  public.console_save_play_update(integer,text,text,text,text,text,boolean) to authenticated;
notify pgrst, 'reload schema';
commit;
