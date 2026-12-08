begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  member_id uuid := gen_random_uuid();
  free_id uuid := gen_random_uuid();
  order_id uuid := gen_random_uuid();
begin
  insert into auth.users(id,email) values
    (owner_id,'cloud-owner@example.test'),
    (member_id,'cloud-member@example.test'),
    (free_id,'cloud-free@example.test');
  insert into public.billing_orders(id,user_id,provider,term,amount_paise,status,access_from,access_until,plan_kind)
    values(order_id,owner_id,'cashfree','yearly',74800,'paid',now()-interval '1 day',now()+interval '1 year','family');
  insert into public.family_seats(order_id,email,member_id)
    values(order_id,'cloud-member@example.test',member_id);
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  assert public.personal_cloud_available();
  perform set_config('request.jwt.claim.sub', member_id::text, true);
  assert public.personal_cloud_available();
  perform set_config('request.jwt.claim.sub', free_id::text, true);
  assert not public.personal_cloud_available();
  insert into public.membership_trials(user_id,ends_at)
    values(free_id,now()+interval '1 day');
  assert not public.personal_cloud_available();
  insert into public.plan_overrides(user_id,plan,until_at)
    values(free_id,'Plus',now()+interval '1 day');
  assert public.personal_cloud_available();
end $$;
rollback;
