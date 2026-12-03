-- Run on a disposable Supabase database with Family Finance installed.
-- Tests a single busy month. The rollback removes the user and all sample data.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  profile uuid;
  size integer;
  previous_size integer := 0;
  period date := date '2026-11-01';
  action text;
  started timestamptz;
  timings double precision[];
  report jsonb;
begin
  insert into auth.users(id,email) values(owner_id,owner_id::text||'@example.test');
  insert into public.billing_orders(user_id,provider,term,amount_paise,status,access_from,access_until,plan_kind)
    values(owner_id,'cashfree','yearly',74800,'paid',now()-interval '1 day',now()+interval '1 year','family');
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  perform public.family_finance('join',owner_id,'{"label":"Benchmark"}');
  select id into strict profile from public.finance_members where household=owner_id and account=owner_id;
  foreach size in array array[1000,100000] loop
    insert into public.finance_entries(household,id,author,member,kind,paise,month,day,category,hidden,version)
      select owner_id,gen_random_uuid(),owner_id,profile,'expense',100,period,period+(i%28),'Category '||(i%15),false,1
      from generate_series(previous_size+1,size) i;
    perform public.finance_reconcile(owner_id,period,true);
    analyze public.finance_entries;
    analyze public.finance_totals;
    foreach action in array array['summary','activity'] loop
      timings := '{}';
      for i in 1..41 loop
        started := clock_timestamp();
        report := public.family_finance(action,owner_id,jsonb_build_object('month',period));
        if i>1 then timings:=array_append(timings,extract(epoch from clock_timestamp()-started)*1000); end if;
      end loop;
      if action='summary' then assert (report->>'spent')::bigint=size*100;
      else assert jsonb_array_length(report)=25; end if;
      raise notice '% entries, % p95 = % ms',size,action,
        (select percentile_disc(0.95) within group(order by t) from unnest(timings) t);
    end loop;
    previous_size:=size;
  end loop;
end $$;
rollback;
