-- Run on a disposable Supabase database with unified Family Finance installed.
-- Tests a single busy month directly against single-source user_expenses. The rollback removes sample data.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  size integer;
  previous_size integer := 0;
  period date := date '2026-11-01';
  period_ms bigint := (extract(epoch from (period::timestamp at time zone 'Asia/Kolkata')) * 1000)::bigint;
  action text;
  started timestamptz;
  timings double precision[];
  report jsonb;
begin
  insert into auth.users(id, email) values(owner_id, owner_id::text || '@example.test');
  insert into public.billing_orders(user_id, provider, term, amount_paise, status, access_from, access_until, plan_kind)
    values(owner_id, 'cashfree', 'yearly', 74800, 'paid', now() - interval '1 day', now() + interval '1 year', 'family');
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  perform public.family_finance('join', owner_id, '{"label":"Benchmark"}');

  foreach size in array array[1000, 100000] loop
    insert into public.user_expenses(user_id, amount, category, payment_method, expense_date, created_at, updated_at, type)
      select
        owner_id,
        1.00,
        'Category ' || (i % 15),
        'UPI',
        period_ms + ((i % 28) * 86400000::bigint) + (i % 1000),
        period_ms + i,
        period_ms + i,
        'expense'
      from generate_series(previous_size + 1, size) i;

    analyze public.user_expenses;
    foreach action in array array['summary', 'activity'] loop
      timings := '{}';
      for i in 1..41 loop
        started := clock_timestamp();
        report := public.family_finance(action, owner_id, jsonb_build_object('month', period));
        if i > 1 then
          timings := array_append(timings, extract(epoch from clock_timestamp() - started) * 1000);
        end if;
      end loop;
      if action = 'summary' then
        assert (report->>'spent')::bigint = size * 100;
      else
        assert jsonb_array_length(report) = 25;
      end if;
      raise notice '% entries, % p95 = % ms', size, action,
        (select percentile_disc(0.95) within group(order by t) from unnest(timings) t);
    end loop;
    previous_size := size;
  end loop;
end $$;
rollback;
