begin;

create function public.console_gateway_credentials(
  gateway_provider text, reveal_field text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  credentials jsonb;
  secret_value text;
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if gateway_provider is null or gateway_provider not in ('cashfree', 'razorpay')
    or (reveal_field is not null and reveal_field not in ('apiSecret', 'webhookSecret'))
    or (gateway_provider = 'cashfree' and reveal_field = 'webhookSecret')
  then
    raise exception 'Unknown payment credential';
  end if;

  credentials := public.billing_gateway_config(gateway_provider);
  perform set_config('response.headers', '[{"Cache-Control":"no-store"}]', true);
  if reveal_field is null then
    return jsonb_build_object('keyId', credentials->>'keyId');
  end if;

  secret_value := credentials->>reveal_field;
  if secret_value is null or secret_value = '' then
    raise exception 'No saved secret';
  end if;
  insert into public.console_audit(actor, action, target, details)
  values (auth.uid(), 'gateway_secret_viewed', gateway_provider,
    jsonb_build_object('field', reveal_field, 'mode', credentials->>'mode'));
  return jsonb_build_object('value', secret_value);
end $$;

revoke all on function public.console_gateway_credentials(text,text) from public, anon, authenticated;
grant execute on function public.console_gateway_credentials(text,text) to authenticated;

create or replace function public.console_save_gateway(
  gateway_provider text, gateway_mode text, key_id text, api_secret text,
  webhook_secret text
) returns void language plpgsql security definer set search_path = '' as $$
declare
  existing public.billing_gateway_configs;
  saved jsonb;
  vault_id uuid;
  credentials text;
  next_key text := nullif(trim(key_id), '');
  next_api_secret text := nullif(trim(api_secret), '');
  next_webhook_secret text := nullif(trim(webhook_secret), '');
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if gateway_provider is null or gateway_provider not in ('cashfree', 'razorpay')
    or gateway_mode is null or gateway_mode not in ('sandbox', 'live')
  then
    raise exception 'Check the credentials and selected environment';
  end if;

  perform pg_advisory_xact_lock(981003);
  select * into existing from public.billing_gateway_configs where provider = gateway_provider;
  if existing.mode is distinct from gateway_mode and existing.provider is not null and exists (
    select 1 from public.billing_orders where provider = gateway_provider
  ) then
    raise exception 'Use a separate Supabase project to change environments after creating orders';
  end if;
  if existing.mode = gateway_mode then
    saved := public.billing_gateway_config(gateway_provider);
    next_key := coalesce(next_key, saved->>'keyId');
    if next_key is distinct from saved->>'keyId' and next_api_secret is null then
      raise exception 'Enter the matching API secret when changing the key ID';
    end if;
    next_api_secret := coalesce(next_api_secret, saved->>'apiSecret');
    next_webhook_secret := coalesce(next_webhook_secret, saved->>'webhookSecret');
  end if;

  if coalesce(length(next_key), 0) not between 1 and 1024
    or coalesce(length(next_api_secret), 0) not between 1 and 1024
    or (gateway_provider = 'razorpay' and (
      coalesce(length(next_webhook_secret), 0) not between 1 and 1024
      or (gateway_mode = 'sandbox' and left(next_key, 9) <> 'rzp_test_')
      or (gateway_mode = 'live' and left(next_key, 9) <> 'rzp_live_')
    )) then
    raise exception 'Check the credentials and selected environment';
  end if;

  credentials := jsonb_build_object(
    'keyId', next_key, 'apiSecret', next_api_secret,
    'webhookSecret', case when gateway_provider = 'cashfree' then next_api_secret else next_webhook_secret end
  )::text;
  if existing.secret_id is null then
    vault_id := vault.create_secret(credentials, 'expencircle_gateway_' || gateway_provider);
  else
    vault_id := existing.secret_id;
    perform vault.update_secret(vault_id, credentials);
  end if;

  insert into public.billing_gateway_configs values (
    gateway_provider, gateway_mode, vault_id, coalesce(existing.active, false), now()
  ) on conflict (provider) do update set
    mode = excluded.mode, active = excluded.active, updated_at = excluded.updated_at;
  insert into public.console_audit(actor, action, target, details) values (
    auth.uid(), 'gateway_credentials_saved', gateway_provider,
    jsonb_build_object('mode', gateway_mode)
  );
end $$;

commit;
