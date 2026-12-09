begin;

create function public.console_set_gateway_active(gateway_provider text, enabled boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  was_active boolean;
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if enabled is null then raise exception 'Choose On or Off'; end if;

  perform pg_advisory_xact_lock(981003);
  select active into was_active from public.billing_gateway_configs where provider = gateway_provider;
  if not found then raise exception 'Save credentials before turning on this provider'; end if;
  if was_active = enabled then return; end if;

  if enabled then
    update public.billing_gateway_configs set active = false
      where active and provider <> gateway_provider;
  end if;
  update public.billing_gateway_configs set active = enabled where provider = gateway_provider;
  insert into public.console_audit(actor, action, target) values (
    auth.uid(),
    case when enabled then 'gateway_activated' else 'gateway_deactivated' end,
    gateway_provider
  );
end $$;

revoke all on function public.console_set_gateway_active(text,boolean) from public, anon, authenticated;
grant execute on function public.console_set_gateway_active(text,boolean) to authenticated;

create or replace function public.console_activate_gateway(gateway_provider text)
returns void language sql security definer set search_path = '' as $$
  select public.console_set_gateway_active(gateway_provider, true)
$$;

-- Named lookups are used for existing payments, subscriptions, refunds and
-- webhook signatures. Only the active-provider lookup can pause new checkout.
create or replace function public.billing_gateway_config(gateway_provider text default null)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select jsonb_build_object('provider', c.provider, 'mode', c.mode) || s.decrypted_secret::jsonb
      from public.billing_gateway_configs c
      join vault.decrypted_secrets s on s.id = c.secret_id
      where (gateway_provider is null and c.active) or c.provider = gateway_provider),
    case when gateway_provider is null and exists (select 1 from public.billing_gateway_configs)
      then jsonb_build_object('paused', true)
    end
  )
$$;

commit;
