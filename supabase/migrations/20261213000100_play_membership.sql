begin;
alter table public.billing_orders drop constraint if exists billing_orders_provider_check;
alter table public.billing_orders add constraint billing_orders_provider_check
  check (provider in ('cashfree','razorpay','google_play'));

-- Never expose purchase tokens through the customer-readable orders table.
create table if not exists public.play_receipts (
  token text primary key,
  owner_id uuid not null references auth.users on delete cascade,
  product text not null,
  order_id uuid references public.billing_orders(id),
  state text not null,
  checked_at timestamptz not null,
  retry_until timestamptz not null,
  test_purchase boolean not null
);
alter table public.play_receipts enable row level security;
revoke all on public.play_receipts from public, anon, authenticated;
grant select,insert,update on public.play_receipts to service_role;
create index if not exists play_due on public.play_receipts(checked_at);

create or replace function public.apply_play_receipt(
  receipt text, buyer uuid, sku text, play_order text, paid_paise integer,
  started timestamptz, ends timestamptz, play_state text, observed timestamptz, is_test boolean
) returns boolean language plpgsql security definer set search_path='' as $$
declare
  previous public.play_receipts;
  current_id uuid;
  seats integer := 0;
  active boolean := play_state in ('SUBSCRIPTION_STATE_ACTIVE','SUBSCRIPTION_STATE_IN_GRACE_PERIOD','SUBSCRIPTION_STATE_CANCELED')
    and ends > now() and started <= now();
begin
  if sku ~ '^family_yearly_[1-4]$' then seats := right(sku,1)::int;
  elsif sku not in ('personal_monthly','personal_yearly') then raise exception 'Invalid Play product'; end if;
  perform pg_advisory_xact_lock(hashtextextended(receipt,0));
  select * into previous from public.play_receipts where token=receipt for update;
  if found then
    if previous.owner_id <> buyer or previous.product <> sku then raise exception 'Receipt mismatch'; end if;
    if previous.checked_at >= observed then return false; end if;
  end if;
  current_id := previous.order_id;
  if active then
    if play_order is null or paid_paise <= 0 then raise exception 'Invalid Play order'; end if;
    insert into public.billing_orders as o(user_id,provider,term,amount_paise,gateway_order,payment_id,status,paid_at,access_from,access_until,plan_kind)
      values(buyer,'google_play',case when sku='personal_monthly' then 'monthly' else 'yearly' end,
        paid_paise,play_order,play_order,'paid',started,started,ends,case when seats>0 then 'family' else 'personal' end)
      on conflict(provider,payment_id) do update set access_until=excluded.access_until
        where o.user_id=buyer returning id into current_id;
    if current_id is null then raise exception 'Order owner mismatch'; end if;
    if previous.order_id is distinct from current_id then
      update public.billing_orders set access_until=least(access_until,started) where id=previous.order_id;
      if seats>0 then
        insert into public.family_seats(order_id,email,member_id)
          select current_id,email,member_id from public.family_seats where order_id=previous.order_id;
        if not found then
          insert into public.family_seats(order_id,email)
            select current_id,current_id::text || '-' || n || '@family-seat.invalid' from generate_series(1,seats) n;
        end if;
      end if;
    end if;
  elsif previous.order_id is not null then
    update public.billing_orders set access_until=least(access_until,now()) where id=previous.order_id;
  else
    return false;
  end if;
  insert into public.play_receipts(token,owner_id,product,order_id,state,checked_at,retry_until,test_purchase)
    values(receipt,buyer,sku,current_id,play_state,observed,
      case when play_state='SUBSCRIPTION_STATE_EXPIRED' then now() else greatest(ends,now())+interval '60 days' end,is_test)
    on conflict(token) do update set order_id=excluded.order_id,state=excluded.state,
      checked_at=excluded.checked_at,retry_until=excluded.retry_until;
  return active;
end $$;
revoke all on function public.apply_play_receipt(text,uuid,text,text,int,timestamptz,timestamptz,text,timestamptz,boolean) from public,anon,authenticated;
grant execute on function public.apply_play_receipt(text,uuid,text,text,int,timestamptz,timestamptz,text,timestamptz,boolean) to service_role;
notify pgrst,'reload schema';
commit;
