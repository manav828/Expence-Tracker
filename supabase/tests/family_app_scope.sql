begin;
do $$
declare
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  outsider uuid := gen_random_uuid();
  oid uuid := gen_random_uuid();
  mon date := date_trunc('month', now() at time zone 'Asia/Kolkata')::date;
  mon_ms bigint := (extract(epoch from (mon::timestamp at time zone 'Asia/Kolkata')) * 1000)::bigint;
  prev_mon_ms bigint := (extract(epoch from ((mon - 1)::timestamp at time zone 'Asia/Kolkata')) * 1000)::bigint;
  pre_join_ms bigint := (extract(epoch from ((mon::timestamp - interval '5 days') at time zone 'Asia/Kolkata')) * 1000)::bigint;
  x_created bigint := 1733800000001;
  y_created bigint := 1733800000002;
  y_uuid uuid;
  refund_id uuid := gen_random_uuid();
  p jsonb;
  r jsonb;
begin
  insert into auth.users(id, email) values
    (a, 'finance-a@example.test'),
    (b, 'finance-b@example.test'),
    (outsider, 'outside@example.test');
  insert into public.billing_orders(id, user_id, provider, term, amount_paise, status, access_from, access_until, plan_kind)
    values(oid, a, 'cashfree', 'yearly', 74800, 'paid', now() - interval '1 day', now() + interval '1 year', 'family');
  insert into public.family_seats(order_id, email, member_id)
    values(oid, 'finance-b@example.test', b);

  -- Pre-join historical personal expense by Manav (included automatically after joining).
  insert into public.user_expenses(user_id, amount, category, payment_method, expense_date, created_at, updated_at, type, family_hidden)
    values(a, 500.00, 'Fuel', 'UPI', pre_join_ms, pre_join_ms, pre_join_ms, 'expense', false);

  perform set_config('request.jwt.claim.sub', b::text, true);
  assert jsonb_array_length(public.family_finance('discover')) = 1;
  perform public.family_finance('join', a, '{"label":"Priya","income":true}');

  -- Personal entries live only in user_expenses (never duplicated into finance_entries).
  insert into public.user_expenses(user_id, amount, category, payment_method, expense_date, created_at, updated_at, type, family_hidden)
    values
      (b, 3000.00, 'Groceries', 'UPI', mon_ms, x_created, x_created, 'expense', false),
      (b, 800.00, 'Medical', 'Card', mon_ms, y_created, y_created, 'expense', true);

  select md5('personal-expense:' || id::text)::uuid into strict y_uuid
  from public.user_expenses where user_id = b and created_at = y_created;

  assert not exists (
    select 1 from public.finance_entries where household = a and author = b
  );

  perform set_config('request.jwt.claim.sub', a::text, true);
  perform public.family_finance('join', a, '{"label":"Manav","income":true}');
  -- Past pre-join month total for Manav is immediately visible.
  assert (public.family_finance('summary', a, jsonb_build_object('month', (mon - 5)))->>'spent')::bigint = 50000;

  perform public.family_finance('budget', a, jsonb_build_object(
    'scope', 'member',
    'target', (select id from public.finance_members where household = a and account = b),
    'paise', 1000000,
    'month', mon
  ));

  r := public.family_finance('summary', a);
  assert r->>'spent' = '380000';
  assert r->'budgets'->0->>'used' = '300000';
  assert jsonb_array_length(public.family_finance('activity', a)) = 1;

  -- Household-native transfer stays in finance_entries and does not affect spent.
  perform public.family_finance('save', a, jsonb_build_object(
    'kind', 'transfer', 'id', gen_random_uuid(), 'operation', gen_random_uuid(), 'version', 0,
    'day', mon, 'month', mon,
    'recipient', (select id from public.finance_members where household = a and account = b),
    'paise', 1500000
  ));
  assert public.family_finance('summary', a)->>'spent' = '380000';

  perform set_config('request.jwt.claim.sub', b::text, true);
  assert public.family_finance('summary', a)->'budgets'->0->>'used' = '380000';
  assert public.family_finance('summary', a)->>'received' = '1500000';
  assert public.family_finance('summary', a)->>'income' = '0';

  -- Editing or deleting in user_expenses immediately updates Family totals.
  update public.user_expenses set family_hidden = true where user_id = b and created_at = x_created;
  assert public.family_finance('summary', a)->>'spent' = '380000';
  delete from public.user_expenses where user_id = b and created_at = x_created;
  assert public.family_finance('summary', a)->>'spent' = '80000';

  -- Split shares project directly from split_shares without duplicate finance_entries rows.
  insert into public.split_groups(id, name, created_by, invite_code) values('finance-trip', 'Trip', a::text, 'finance-qa');
  insert into public.split_members(id, group_id, user_id, name) values
    ('finance-m1', 'finance-trip', a::text, 'Manav'),
    ('finance-m2', 'finance-trip', b::text, 'Priya'),
    ('finance-m3', 'finance-trip', null, 'Guest');
  insert into public.split_expenses(id, group_id, title, total_amount, paid_by_member_id, added_by_member_id)
    values('finance-dinner', 'finance-trip', 'Dinner', 900, 'finance-m2', 'finance-m2');
  insert into public.split_shares(id, expense_id, member_id, share_amount) values
    ('finance-s1', 'finance-dinner', 'finance-m1', 300),
    ('finance-s2', 'finance-dinner', 'finance-m2', 350),
    ('finance-s3', 'finance-dinner', 'finance-m3', 250);
  assert public.family_finance('summary', a)->>'spent' = '145000';

  -- Linking personal expense payment prevents double counting until split expense is deleted.
  insert into public.user_expenses(user_id, amount, category, payment_method, expense_date, created_at, updated_at, type, split_payment_id)
    values(b, 900.00, 'Dinner', 'UPI', mon_ms, 1733800000003, 1733800000003, 'expense', 'finance-dinner');
  assert public.family_finance('summary', a)->>'spent' = '145000';

  delete from public.split_expenses where id = 'finance-dinner';
  assert public.family_finance('summary', a)->>'spent' = '170000';

  -- Shared income and household refund.
  insert into public.user_expenses(user_id, amount, category, payment_method, expense_date, created_at, updated_at, type)
    values(b, 5000.00, 'Bonus', 'Bank', mon_ms, 1733800000004, 1733800000004, 'income');
  assert public.family_finance('summary', a)->>'income' = '500000';
  assert public.family_finance('summary', a)->>'spent' = '170000';

  p := jsonb_build_object(
    'id', refund_id, 'operation', gen_random_uuid(), 'version', 0,
    'day', mon, 'month', mon, 'kind', 'refund', 'paise', 10000, 'category', 'Refund'
  );
  perform public.family_finance('save', a, p);
  assert public.family_finance('summary', a)->>'spent' = '160000';

  begin
    perform public.family_finance('save', a, p || jsonb_build_object('operation', gen_random_uuid(), 'version', 0));
    raise exception 'stale save succeeded';
  exception when others then
    if sqlerrm <> 'Family entry changed. Refresh before editing.' then raise; end if;
  end;

  -- Second earner income in user_expenses + guardian-managed dependant in finance_entries.
  perform set_config('request.jwt.claim.sub', a::text, true);
  insert into public.user_expenses(user_id, amount, category, payment_method, expense_date, created_at, updated_at, type)
    values(a, 8000.00, 'Salary', 'Bank', mon_ms, 1733800000005, 1733800000005, 'income');
  assert public.family_finance('summary', a)->>'income' = '1300000';
  assert public.family_finance('summary', a)->>'spent' = '160000';

  perform public.family_finance('dependant', a, '{"label":"Child"}');
  p := jsonb_build_object(
    'id', gen_random_uuid(), 'operation', gen_random_uuid(), 'version', 0,
    'kind', 'expense', 'month', mon - 1, 'day', mon - 1,
    'member', (select id from public.finance_members where household = a and guardian = a),
    'paise', 12550, 'category', 'Books'
  );
  perform public.family_finance('save', a, p);
  assert public.family_finance('summary', a, jsonb_build_object('month', mon - 1))->>'spent' = '62550';

  perform set_config('request.jwt.claim.sub', b::text, true);
  begin
    perform public.family_finance('delete', a, p || jsonb_build_object('operation', gen_random_uuid(), 'version', 1));
    raise exception 'another member deleted an entry';
  exception when others then
    if sqlerrm <> 'Only the author can change this entry' then raise; end if;
  end;

  -- Period combines shared daily buckets plus private monthly totals (hidden entry y omitted from ledger).
  r := public.family_finance('period', a, jsonb_build_object('start', mon, 'end', (mon + interval '1 month' - interval '1 day')::date));
  assert coalesce((select sum((v->>'paise')::bigint) from jsonb_array_elements(r->'daily') v where v->>'kind' = 'expense'), 0)
       + coalesce((select sum((v->>'paise')::bigint) from jsonb_array_elements(r->'private') v where v->>'kind' = 'expense'), 0) = 160000;
  assert not exists (select from jsonb_array_elements(r->'ledger') v where v->>'id' = y_uuid::text);

  -- Family bill records one household expense on idempotent retry.
  p := jsonb_build_object('id', gen_random_uuid(), 'title', 'Internet', 'amount', 499, 'category', 'Bills', 'frequency', 'one_time', 'updated_at', 1, 'next_due_date', 1234);
  perform public.family_finance('bill_save', a, jsonb_build_object('id', p->>'id', 'version', 0, 'bill', p));
  r := jsonb_build_object('id', p->>'id', 'version', 1, 'occurrence', '1234', 'day', mon,
    'bill', p || jsonb_build_object('updated_at', 2, 'next_due_date', 5678, 'last_paid_date', 1234));
  perform public.family_finance('bill_pay', a, r);
  perform public.family_finance('bill_pay', a, r);
  assert public.family_finance('summary', a)->>'spent' = '209900';
  perform public.family_finance('bill_delete', a, jsonb_build_object('id', p->>'id', 'version', 2));
  assert jsonb_array_length(public.family_finance('bills', a)) = 0;

  perform set_config('request.jwt.claim.sub', outsider::text, true);
  begin
    perform public.family_finance('summary', a);
    raise exception 'unauthorized read succeeded';
  exception when others then
    if sqlerrm <> 'Family access unavailable' then raise; end if;
  end;

  update public.billing_orders set access_from = now() - interval '1 year', access_until = now() - interval '1 minute' where id = oid;
  perform set_config('request.jwt.claim.sub', b::text, true);
  assert public.family_finance('discover')->0->>'readOnly' = 'true';
  assert public.family_finance('summary', a)->>'spent' = '209900';
  begin
    perform public.family_finance('preferences', a, '{}');
    raise exception 'expired family wrote';
  exception when others then
    if sqlerrm <> 'Family access unavailable' then raise; end if;
  end;

  delete from public.family_seats where order_id = oid and member_id = b;
  assert jsonb_array_length(public.family_finance('discover')) = 0;
  assert not has_table_privilege('authenticated', 'public.finance_entries', 'select');
end $$;
rollback;
