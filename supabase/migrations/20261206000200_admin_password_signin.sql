-- Admin access remains restricted to authenticated users on the owner allowlist.
-- Owners may sign in with their account password without an MFA challenge.
begin;
create or replace function public.console_owner() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.admin_owners where user_id = auth.uid());
$$;
commit;
