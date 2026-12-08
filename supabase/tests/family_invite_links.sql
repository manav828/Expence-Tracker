begin;
do $$
declare
  head uuid:=gen_random_uuid();
  member uuid:=gen_random_uuid();
  other uuid:=gen_random_uuid();
  ord uuid:=gen_random_uuid();
  invite uuid;
  old_invite uuid;
  checkout jsonb;
  price int;
  slot text;
begin
  insert into auth.users(id,email) values(head,'invite-head@example.test'),
    (member,'invite-member@example.test'),(other,'invite-other@example.test');
  update public.billing_settings set enabled=true where id;
  select amount_paise+34900 into price from public.plus_prices where term='yearly';
  checkout := public.membership_begin_family_subscription(head,'cashfree','live','yearly',1,price,price);
  ord := (checkout->'order'->>'id')::uuid;
  assert checkout->'subscription'->>'seat_count'='1';
  update public.billing_subscriptions set gateway_subscription_id='qa-family-invite-checkout' where id=(checkout->'subscription'->>'id')::uuid;
  assert public.membership_begin_family_subscription(head,'cashfree','live','yearly',1,price,price)->'order'->>'id'=ord::text;
  select email into slot from public.family_seats where order_id=ord;
  perform set_config('request.jwt.claim.sub',head::text,true);
  assert public.family_invites('status')->>'active'='false';
  update public.billing_orders set status='paid',
    access_from=now()-interval '1 day', access_until=now()+interval '1 year' where id=ord;
  invite := (public.family_invites('link')->>'token')::uuid;
  old_invite := invite;
  invite := (public.family_invites('link')->>'token')::uuid;
  perform set_config('request.jwt.claim.sub',member::text,true);
  begin
    perform public.family_invites('request',old_invite);
    raise exception 'Replaced link accepted';
  exception when others then
    if sqlerrm <> 'This invitation has expired or is invalid' then raise; end if;
  end;
  assert public.family_invites('request',invite)->>'state'='requested';
  assert jsonb_array_length(public.family_finance('discover'))=0;
  perform set_config('request.jwt.claim.sub',other::text,true);
  perform public.family_invites('request',invite);
  perform set_config('request.jwt.claim.sub',head::text,true);
  assert jsonb_array_length(public.family_invites('status')->'requests')=2;
  perform public.family_invites('approve',person=>member);
  begin
    perform public.family_invites('approve',person=>other);
    raise exception 'Seat limit exceeded';
  exception when others then
    if sqlerrm <> 'No unassigned paid seats' then raise; end if;
  end;
  perform set_config('request.jwt.claim.sub',member::text,true);
  assert jsonb_array_length(public.family_finance('discover'))=1;
  assert public.family_invites('request',invite)->>'state'='member';
  perform set_config('request.jwt.claim.sub',head::text,true);
  perform public.family_invites('remove',seat_email=>slot);
  perform public.family_invites('approve',person=>other);
  perform set_config('request.jwt.claim.sub',member::text,true);
  assert jsonb_array_length(public.family_finance('discover'))=0;
  perform set_config('request.jwt.claim.sub',other::text,true);
  assert jsonb_array_length(public.family_finance('discover'))=1;
end $$;
rollback;
