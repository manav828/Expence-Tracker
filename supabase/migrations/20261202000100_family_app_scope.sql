begin;
-- Daily summaries power the shared analytics without loading transaction history.
alter table public.finance_entries add column note text, add column payment_method text,
 add column receipt_url text, add column occurred_at timestamptz;
create index finance_share_projection_key on public.split_shares ((md5('family-split:'||id)::uuid));
create table public.finance_daily(
 household uuid not null references public.finance_households, day date not null,
 member uuid not null, kind text not null, category text not null,
 paise bigint not null, quantity bigint not null,
 primary key(household,day,member,kind,category)
);
create function public.finance_apply_day(e public.finance_entries,factor int) returns void
language plpgsql set search_path='' as $$
begin
 if e.deleted or e.hidden or e.split_payment is not null or e.kind='transfer' then return; end if;
 insert into public.finance_daily as t values(e.household,e.day,e.member,
 case when e.kind='refund' then 'expense' else e.kind end,coalesce(e.category,''),
 factor*e.paise*case when e.kind='refund' then -1 else 1 end,factor)
 on conflict(household,day,member,kind,category) do update
 set paise=t.paise+excluded.paise,quantity=t.quantity+excluded.quantity;
end $$;
create function public.finance_daily_change() returns trigger language plpgsql
security definer set search_path='' as $$
begin
 if tg_op<>'INSERT' then perform public.finance_apply_day(old,-1); end if;
 if tg_op<>'DELETE' then perform public.finance_apply_day(new,1); end if;
 return null;
end $$;
create trigger finance_daily_ledger after insert or update or delete on public.finance_entries
for each row execute function public.finance_daily_change();
insert into public.finance_daily select household,day,member,
 case when kind='refund' then 'expense' else kind end,coalesce(category,''),
 sum(paise*case when kind='refund' then -1 else 1 end),count(*)
 from public.finance_entries where not hidden and not deleted and split_payment is null and kind<>'transfer'
 group by 1,2,3,4,5;
create index finance_period_activity on public.finance_entries(household,day desc,id desc)
 where not hidden and not deleted and split_payment is null;
create table public.finance_bills(
 household uuid not null references public.finance_households,
 id uuid not null, author uuid not null references auth.users, payload jsonb not null,
 primary key(household,id)
);
create table public.finance_groups(
 household uuid not null references public.finance_households,
 group_id text not null references public.split_groups on delete cascade,
 primary key(household,group_id)
);
alter table public.finance_daily enable row level security;
alter table public.finance_bills enable row level security;
alter table public.finance_groups enable row level security;
revoke all on public.finance_daily,public.finance_bills,public.finance_groups from public,anon,authenticated;
revoke all on function public.finance_apply_day(public.finance_entries,int),public.finance_daily_change() from public,anon,authenticated;

alter function public.family_finance(text,uuid,jsonb) rename to family_finance_core;
revoke all on function public.family_finance_core(text,uuid,jsonb) from public,anon,authenticated;
create function public.family_finance(action text,h uuid default null,p jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb; me public.finance_members; bill public.finance_bills;
 start_day date; end_day date; eid uuid; updated jsonb; row_id uuid; old_version bigint; ledger_rows jsonb;
begin
 if action not in ('period','bills','bill_save','bill_delete','bill_pay','budget_delete','groups','group_link') then
   result:=public.family_finance_core(action,h,p);
   if action='save' then
     update public.finance_entries set
       note=case when not hidden then left(p->>'note',500) end,
       payment_method=case when not hidden then left(p->>'payment_method',60) end,
       receipt_url=case when not hidden then left(p->>'receipt_url',2048) end,
       occurred_at=case when not hidden then (p->>'occurred_at')::timestamptz end
     where household=h and id=(p->>'id')::uuid and author=auth.uid() and version=result::text::int;
   end if;
   return result;
 end if;
 -- The same membership check protects every family surface, including archives.
 result:=public.family_finance_core('summary',h,p);
 select * into strict me from public.finance_members where household=h and account=auth.uid() and participating;
 if action='period' then
   start_day:=(p->>'start')::date;end_day:=(p->>'end')::date;
   if start_day is null or end_day is null or end_day<start_day or end_day>start_day+interval '25 years' then raise exception 'Invalid date range'; end if;
   ledger_rows:=coalesce((select jsonb_agg(to_jsonb(a) order by day desc,id desc) from (
     select id,author,member,recipient,day,kind,paise,category,note,payment_method,receipt_url,occurred_at,version,
     exists(select from public.split_shares ss where md5('family-split:'||ss.id)::uuid=finance_entries.id) as source_split
     from public.finance_entries where household=h and not hidden and not deleted and split_payment is null
     and day between start_day and end_day
     and (p->>'cursor' is null or (day,id)<((p->>'cursor_day')::date,(p->>'cursor')::uuid))
     order by day desc,id desc limit 25
   ) a),'[]');
   if coalesce((p->>'ledger_only')::boolean,false) then return jsonb_build_object('ledger',ledger_rows); end if;
   return jsonb_build_object('summary',result,
   'daily',coalesce((select jsonb_agg(to_jsonb(a)) from (
     select day,kind,category,sum(paise) paise,sum(quantity) quantity from public.finance_daily
     where household=h and day between start_day and end_day group by day,kind,category having sum(quantity)>0
   ) a),'[]'),
   'private',coalesce((select jsonb_agg(to_jsonb(a)) from (
     select month,kind,sum(paise) paise from public.finance_totals where household=h and hidden
     and month>=date_trunc('month',start_day)::date and month<=end_day and kind in ('expense','income')
     group by month,kind having sum(paise)<>0
   ) a),'[]'),
   'ledger',ledger_rows);
 end if;
 if action='bills' then return coalesce((select jsonb_agg(payload||jsonb_build_object('author',author)) from public.finance_bills where household=h),'[]'); end if;
 if action='groups' then return coalesce((select jsonb_agg(f.group_id) from public.finance_groups f where f.household=h and exists(
 select from public.split_members sm where sm.group_id=f.group_id and sm.user_id=auth.uid()::text)),'[]'); end if;
 if not exists(select from public.finance_owners() o where o=h) then raise exception 'Family history is read only'; end if;
 perform 1 from public.finance_households where id=h for update;
 if action='group_link' then
   if not exists(select from public.split_groups g where g.id=p->>'group_id' and g.user_id=auth.uid()::text) then raise exception 'Only the group owner can link this group'; end if;
   insert into public.finance_groups values(h,p->>'group_id') on conflict do nothing;
 elsif action='budget_delete' then
   if not (me.manager or h=auth.uid()) then raise exception 'Family manager required'; end if;
   delete from public.finance_budgets where household=h and month=date_trunc('month',(p->>'month')::date)::date and scope=coalesce(p->>'scope','category') and target=coalesce(p->>'target',p->>'category');
 elsif action in ('bill_save','bill_delete','bill_pay') then
   row_id:=(p->>'id')::uuid;
   select * into bill from public.finance_bills where household=h and id=row_id for update;
   if action='bill_pay' then
     eid:=md5('family-bill:'||h||row_id||(p->>'occurrence'))::uuid;
     if exists(select from public.finance_entries where household=h and id=eid) then return bill.payload; end if;
   end if;
   if bill.id is not null and bill.author<>auth.uid() and not me.manager and h<>auth.uid() and action<>'bill_pay' then raise exception 'Only the author or manager can change this bill'; end if;
   if coalesce((bill.payload->>'updated_at')::bigint,0)<>coalesce((p->>'version')::bigint,0) then raise exception 'Bill changed. Refresh before editing.'; end if;
   if action='bill_delete' then delete from public.finance_bills where household=h and id=row_id;
   elsif action='bill_save' then
     updated:=p->'bill';
     if coalesce(updated->>'id','')<>row_id::text or
       coalesce((updated->>'amount')::numeric,0)<=0 or (updated->>'amount')::numeric>9999999999.99 or
       coalesce(trim(updated->>'title'),'')='' or updated->>'next_due_date' is null or
       coalesce(updated->>'frequency','') not in ('one_time','weekly','monthly','quarterly','yearly','custom_days')
       or updated->>'split_group_id' is not null then raise exception 'Invalid family bill'; end if;
     insert into public.finance_bills values(h,row_id,auth.uid(),updated) on conflict(household,id) do update set payload=excluded.payload;
   else
     if bill.id is null or bill.payload->>'next_due_date'<>p->>'occurrence' then raise exception 'Bill occurrence changed'; end if;
     perform public.family_finance_core('save',h,jsonb_build_object('id',eid,'operation',eid,'version',0,
       'month',p->>'day','day',p->>'day','kind','expense','paise',round((bill.payload->>'amount')::numeric*100),
       'category',bill.payload->>'category','hidden',me.hide_default));
     update public.finance_entries set
      note=case when not hidden then 'Paid bill: '||left(bill.payload->>'title',100) end,
      payment_method=case when not hidden then left(coalesce(p->>'payment_method',bill.payload->>'payment_method'),60) end,
      occurred_at=case when not hidden then (p->>'occurred_at')::timestamptz end
     where household=h and id=eid;
     updated:=p->'bill';
     if updated->>'id'<>row_id::text or
       (updated-array['last_paid_date','next_due_date','is_completed','updated_at']) is distinct from
       (bill.payload-array['last_paid_date','next_due_date','is_completed','updated_at'])
       then raise exception 'Invalid bill payment update'; end if;
     update public.finance_bills set payload=updated where household=h and id=row_id;
   end if;
 else raise exception 'Unknown family action'; end if;
 update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=h;
 return coalesce(updated,'true');
end $$;
revoke all on function public.family_finance(text,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.family_finance(text,uuid,jsonb) to authenticated;

-- Reconciliation checks both read models under the household lock.
alter function public.finance_reconcile(uuid,date,boolean) rename to finance_reconcile_monthly;
revoke all on function public.finance_reconcile_monthly(uuid,date,boolean) from public,anon,authenticated,service_role;
create function public.finance_reconcile(h uuid,m date,repair boolean default false) returns boolean
language plpgsql security definer set search_path='' as $$
declare monthly_drift boolean; daily_drift boolean;
begin
 perform 1 from public.finance_households where id=h for update;
 monthly_drift:=public.finance_reconcile_monthly(h,m,repair);
 with expected as (
  select day,member,case when kind='refund' then 'expense' else kind end kind,coalesce(category,'') category,
  sum(paise*case when kind='refund' then -1 else 1 end) paise,count(*) quantity
  from public.finance_entries where household=h and month=m and not hidden and not deleted and split_payment is null and kind<>'transfer'
  group by 1,2,3,4
 ), actual as (select day,member,kind,category,paise,quantity from public.finance_daily where household=h and day>=m and day<m+interval '1 month')
 select exists(select from expected full join actual using(day,member,kind,category)
 where coalesce(expected.paise,0)<>coalesce(actual.paise,0) or coalesce(expected.quantity,0)<>coalesce(actual.quantity,0)) into daily_drift;
 if repair and daily_drift then
  delete from public.finance_daily where household=h and day>=m and day<m+interval '1 month';
  insert into public.finance_daily select h,day,member,case when kind='refund' then 'expense' else kind end,coalesce(category,''),
   sum(paise*case when kind='refund' then -1 else 1 end),count(*)
   from public.finance_entries where household=h and month=m and not hidden and not deleted and split_payment is null and kind<>'transfer'
   group by 1,2,3,4,5;
  update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=h;
 end if;
 return monthly_drift or daily_drift;
end $$;
revoke all on function public.finance_reconcile(uuid,date,boolean) from public,anon,authenticated;
grant execute on function public.finance_reconcile(uuid,date,boolean) to service_role;
commit;
