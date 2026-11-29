-- Run in a test database with the membership and ad migrations applied.
begin;
insert into auth.users(id, is_anonymous, created_at) values
  ('01000000-0000-4000-8000-000000000001', false, now() - interval '1 year'),
  ('02000000-0000-4000-8000-000000000002', false, now()),
  ('ff000000-0000-4000-8000-000000000003', false, now() - interval '1 year'),
  ('04000000-0000-4000-8000-000000000004', true, now() - interval '1 year');
update public.billing_settings set enabled = true, trial_eligible_from = now() - interval '1 month';

do $$
declare
  reader constant uuid := '01000000-0000-4000-8000-000000000001';
  owner_id constant uuid := '02000000-0000-4000-8000-000000000002';
  family_order uuid;
begin
  assert not has_function_privilege('anon','public.breakdown_ad_slot(boolean)','execute');
  assert not has_table_privilege('authenticated','public.breakdown_ad_caps','update');
  perform set_config('request.jwt.claim.sub','ff000000-0000-4000-8000-000000000003',true);
  assert not public.breakdown_ad_slot(true), 'holdout';
  perform set_config('request.jwt.claim.sub','04000000-0000-4000-8000-000000000004',true);
  assert not public.breakdown_ad_slot(true), 'anonymous account';
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  assert not public.breakdown_ad_slot(true), 'unstarted introductory month';
  update public.billing_settings set trial_eligible_from = now() - interval '3 months';
  update auth.users set created_at = now() - interval '2 months' where id = owner_id;
  assert public.breakdown_ad_slot(false), 'Free user after introductory month';
  insert into public.billing_subscriptions(user_id, provider, mode, term, plan_kind,
    initial_amount_paise, recurring_amount_paise, status)
  values(owner_id, 'cashfree', 'live', 'monthly', 'personal', 5900, 5900, 'active');
  assert not public.breakdown_ad_slot(true), 'active recurring subscription';
  delete from public.billing_subscriptions where user_id = owner_id;

  perform set_config('request.jwt.claim.sub',reader::text,true);
  assert public.breakdown_ad_slot(false) and public.breakdown_ad_slot(false), 'preflight';
  assert not exists(select from public.breakdown_ad_caps where user_id = reader);
  assert public.breakdown_ad_slot(true), 'first phone';
  assert not public.breakdown_ad_slot(true), 'second phone, same account';
  update public.breakdown_ad_caps set displays = array[now() - interval '25 hours',
    now() - interval '70 hours', now() - interval '130 hours'] where user_id = reader;
  assert not public.breakdown_ad_slot(true), 'rolling weekly cap';
  update public.breakdown_ad_caps set displays[3] = now() - interval '169 hours' where user_id = reader;
  assert public.breakdown_ad_slot(true), 'weekly window has room';
  assert (select cardinality(displays) = 3 from public.breakdown_ad_caps where user_id = reader);
  delete from public.breakdown_ad_caps where user_id = reader;

  insert into public.membership_trials(user_id,ends_at) values(reader,now() + interval '1 day');
  assert not public.breakdown_ad_slot(true), 'active trial';
  update public.membership_trials set ends_at = now() - interval '1 day' where user_id = reader;
  assert public.breakdown_ad_slot(false), 'expired trial';

  insert into public.billing_orders(user_id, provider, term, amount_paise, status, access_from, access_until, plan_kind)
  values(owner_id,'cashfree','yearly',74800,'paid',now(),now() + interval '1 year','family') returning id into family_order;
  insert into public.family_seats(order_id,email,member_id) values(family_order,'member@example.com',reader);
  assert not public.breakdown_ad_slot(true), 'covered Family member';
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  assert not public.breakdown_ad_slot(true), 'paid owner';
  update public.billing_orders set plan_kind = 'personal' where id = family_order;
  assert not public.breakdown_ad_slot(true), 'paid Personal';
  delete from public.family_seats where order_id = family_order;
  perform set_config('request.jwt.claim.sub',reader::text,true);
  update public.billing_settings set enabled = false;
  assert not public.breakdown_ad_slot(true), 'membership unavailable';
end $$;
rollback;
