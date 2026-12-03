begin;
-- A household follows the subscription owner across renewal orders.
create table public.finance_households (
 id uuid primary key references auth.users, revision bigint not null default 0,
 changed_at timestamptz not null default now()
);
create table public.finance_members (
 id uuid primary key default gen_random_uuid(), household uuid not null references public.finance_households,
 account uuid references auth.users, label text not null, guardian uuid references auth.users,
 link_email text, participating boolean not null default true, manager boolean not null default false, joined_at timestamptz not null default now(),
 shares_income boolean not null default false, hide_default boolean not null default false,
 unique(household,account), unique(household,id)
);
create unique index finance_dependant_invite on public.finance_members(household,link_email) where link_email is not null;
create table public.finance_entries (
 household uuid not null, id uuid not null, author uuid not null, member uuid not null,
 kind text not null check(kind in ('expense','income','transfer','refund')), paise bigint not null check(paise between 1 and 999999999999),
 month date not null, day date, category text, hidden boolean not null,
 split_payment text references public.split_expenses(id) on delete set null, recipient uuid, deleted boolean not null default false, version int not null, primary key(household,id),
 foreign key(household,member) references public.finance_members(household,id),
 foreign key(household,recipient) references public.finance_members(household,id)
);
create index finance_activity_idx on public.finance_entries(household,month,day desc,id desc) where not hidden and not deleted and split_payment is null;
create index finance_reconcile_idx on public.finance_entries(household,month);
create table public.finance_totals (
 household uuid not null, month date not null, member uuid not null, kind text not null,
 hidden boolean not null, category text not null, paise bigint not null, primary key(household,month,member,kind,hidden,category)
);
create table public.finance_budgets (
 household uuid not null references public.finance_households, month date not null, scope text not null check(scope in ('household','member','category')),
 target text not null, paise bigint not null check(paise>0), primary key(household,month,scope,target)
);
create table public.finance_operations (
 household uuid not null, actor uuid not null, operation uuid not null, result int not null,
 primary key(household,actor,operation)
);
do $$ declare t text; begin
 foreach t in array array['finance_households','finance_members','finance_entries','finance_totals','finance_operations','finance_budgets'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
 end loop;
end $$;

create function public.finance_owners() returns setof uuid language sql stable security definer set search_path='' as $$
 select o.user_id from public.billing_orders o where o.user_id=auth.uid() and o.plan_kind='family' and public.membership_order_usable(o.id,true)
 union select o.user_id from public.family_seats s join public.billing_orders o on o.id=s.order_id
 where s.member_id=auth.uid() and o.plan_kind='family' and public.membership_order_usable(o.id,true)
$$;

-- Only participants on the most recent expired order retain read access.
-- A subsequent family order immediately supersedes that membership list.
create function public.finance_archives() returns setof uuid language sql stable security definer set search_path='' as $$
 select fm.household from public.finance_members fm
 join lateral (select o.* from public.billing_orders o where o.user_id=fm.household and o.plan_kind='family' and o.status='paid'
 order by o.access_until desc,o.id desc limit 1) latest on true
 where fm.account=auth.uid() and fm.participating and latest.access_until<=now() and public.membership_order_usable(latest.id,false)
 and (latest.user_id=auth.uid() or exists(select from public.family_seats s where s.order_id=latest.id and s.member_id=auth.uid()))
$$;
revoke all on function public.finance_archives() from public,anon,authenticated;
create function public.finance_apply(e public.finance_entries, factor int) returns void language plpgsql set search_path='' as $$
begin
 if e.deleted or e.split_payment is not null then return; end if;
 if e.kind='transfer' then
   insert into public.finance_totals as t values(e.household,e.month,e.member,'sent',false,'',factor*e.paise),
     (e.household,e.month,e.recipient,'received',false,'',factor*e.paise)
   on conflict(household,month,member,kind,hidden,category) do update set paise=t.paise+excluded.paise;
   return;
 end if;
 insert into public.finance_totals as t values(e.household,e.month,e.member,
 case when e.kind='refund' then 'expense' else e.kind end,e.hidden,coalesce(e.category,''),
 factor*e.paise*case when e.kind='refund' then -1 else 1 end)
 on conflict(household,month,member,kind,hidden,category) do update set paise=t.paise+excluded.paise;
end $$;

create function public.family_finance(action text, h uuid default null, p jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); me public.finance_members; old public.finance_entries; e public.finance_entries;
 m date; v int; chosen uuid; op uuid; n bigint; target text; scope text; member_list jsonb;
begin
 if u is null then raise exception 'Sign in required'; end if;
 if action='discover' then return coalesce((select jsonb_agg(jsonb_build_object('id',owner,'joined',coalesce(fm.participating,false),
 'readOnly',archive,'label',coalesce(au.raw_user_meta_data->>'full_name',split_part(au.email,'@',1),'Family'),
 'income',fm.shares_income,'hidden',fm.hide_default,'member',fm.id,'joinedAt',fm.joined_at))
 from (select o as owner,false as archive from public.finance_owners() o union all select o,true from public.finance_archives() o) accessible join auth.users au on au.id=owner left join public.finance_members fm on fm.household=owner and fm.account=u),'[]'); end if;
 if h is null or not exists(select 1 from public.finance_owners() owner where owner=h) then
 if action not in ('summary','activity') or not exists(select from public.finance_archives() a where a=h) then raise exception 'Family access unavailable'; end if; end if;
 if action='join' then
 insert into public.finance_households(id) values(h) on conflict do nothing;
 update public.finance_members fm set account=u,guardian=null,link_email=null,joined_at=now(),participating=true,
 shares_income=coalesce((p->>'income')::boolean,false),hide_default=coalesce((p->>'hidden')::boolean,false)
 where fm.household=h and fm.account is null and fm.link_email=(select lower(email) from auth.users where id=u and email_confirmed_at is not null)
 and not exists(select from public.finance_members existing where existing.household=h and existing.account=u);
 insert into public.finance_members(household,account,label,shares_income,hide_default)
 values(h,u,left(coalesce(nullif(trim(p->>'label'),''),'Member'),60),coalesce((p->>'income')::boolean,false),coalesce((p->>'hidden')::boolean,false))
 on conflict(household,account) do update set participating=true,joined_at=now(),shares_income=excluded.shares_income,hide_default=excluded.hide_default where not finance_members.participating;
 update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=h;
 return 'true'; end if;
 select * into strict me from public.finance_members where household=h and account=u and participating;
 m:=date_trunc('month',coalesce((p->>'month')::date,(now() at time zone 'Asia/Kolkata')::date))::date;
 if action='own' then return (select jsonb_build_object('hidden',hidden,'version',version) from public.finance_entries where household=h and author=u and id=(p->>'id')::uuid); end if;
 if action='summary' then
 with seats as (
   select s.member_id from public.family_seats s join public.billing_orders o on o.id=s.order_id
   where o.user_id=h and o.plan_kind='family' and public.membership_order_usable(o.id,true)
 )
 select jsonb_agg(jsonb_build_object('id',id,'name',label,'managed',guardian is not null,'mine',guardian=u,
 'active',participating and (account=h or account is null or account in (select member_id from seats)),
 'sharesIncome',shares_income,'manager',manager,'account',account) order by label,id)
 into member_list from public.finance_members where household=h;
 return jsonb_build_object('revision',(select revision from public.finance_households where id=h),'updated',(select changed_at from public.finance_households where id=h),
 'members',(select jsonb_agg(fm-'sharesIncome') from jsonb_array_elements(member_list) fm),'owner',u=h,'manager',u=h or me.manager,'me',me.id,
 'seats',(select 1+count(distinct s.email) from public.family_seats s join public.billing_orders o on o.id=s.order_id where o.user_id=h and public.membership_order_usable(o.id,true)),
 'incomeMembers',(select count(*) from jsonb_array_elements(member_list) fm where fm->>'sharesIncome'='true' and fm->>'active'='true'),
 'received',coalesce((select sum(paise) from public.finance_totals where household=h and month=m and kind='received' and member=me.id),0),
 'sent',coalesce((select sum(paise) from public.finance_totals where household=h and month=m and kind='sent' and member=me.id),0),
 'spent',coalesce((select sum(paise) from public.finance_totals where household=h and month=m and kind='expense'),0),
 'income',coalesce((select sum(paise) from public.finance_totals where household=h and month=m and kind='income'),0),
 'categories',coalesce((select jsonb_agg(to_jsonb(k) order by amount desc) from (
 select case when hidden then 'Private spending' else category end as label,hidden,sum(paise) amount from public.finance_totals
 where household=h and month=m and kind='expense' group by 1,2 having sum(paise)<>0 order by hidden desc,amount desc limit 5) k),'[]'),
 'budgets',coalesce((select jsonb_agg(to_jsonb(b)) from (
 select b.scope,b.target,b.paise,coalesce((select sum(t.paise) from public.finance_totals t where t.household=h and t.month=m and t.kind='expense'
 and (b.scope='household' or (b.scope='category' and not t.hidden and t.category=b.target)
 or (b.scope='member' and t.member::text=b.target and (not t.hidden or t.member=me.id)))),0) used from public.finance_budgets b where household=h and month=m) b),'[]'));
 end if;
 if action='split_matches' then return coalesce((select jsonb_agg(to_jsonb(a)) from (
 select x.id,x.title,(x.created_at at time zone 'Asia/Kolkata')::date as day from public.split_members sm join public.split_expenses x on x.paid_by_member_id=sm.id and x.group_id=sm.group_id
 where sm.user_id=u::text and round(x.total_amount*100)=(p->>'paise')::bigint
 and x.created_at>=greatest(me.joined_at,((p->>'day')::date-2)::timestamp at time zone 'Asia/Kolkata')
 and x.created_at<((p->>'day')::date+3)::timestamp at time zone 'Asia/Kolkata' order by x.created_at desc limit 5) a),'[]');end if;
 if action='matches' then return coalesce((select jsonb_agg(to_jsonb(a)) from (
 select id,day,member,recipient,paise,kind,category from public.finance_entries where household=h and not deleted and not hidden
 and month=m and paise=(p->>'paise')::bigint and day between (p->>'day')::date-2 and (p->>'day')::date+2
 and kind='transfer' and (case when p->>'direction'='income' then recipient=me.id else member=me.id end) order by day desc limit 5) a),'[]');end if;
 if action='activity' then return coalesce((select jsonb_agg(to_jsonb(a) order by day desc,id desc) from (
 select id,day,member,kind,paise,category,recipient,version from public.finance_entries where household=h and month=m and not hidden and not deleted and split_payment is null
 and (p->>'cursor' is null or (day,id)<((p->>'day')::date,(p->>'cursor')::uuid)) order by day desc,id desc limit 25) a),'[]'); end if;
 -- Serialize a family's small writes, including first insert, replay and cross-month moves.
 perform 1 from public.finance_households where id=h for update;
 if action='preferences' then
 update public.finance_members set shares_income=(p->>'income')::boolean,hide_default=(p->>'hidden')::boolean where id=me.id;
 elsif action='leave' then
 update public.finance_members set participating=false,manager=false,shares_income=false where id=me.id;
 elsif action='link' and (h=u or me.manager) then
 update public.finance_members set link_email=lower(trim(p->>'email')) where household=h and id=(p->>'member')::uuid and guardian=u and account is null;
 if not found then raise exception 'Choose your managed member'; end if;
 elsif action='dependant' and (me.manager or h=u) then
 insert into public.finance_members(household,label,guardian) values(h,left(nullif(trim(p->>'label'),''),60),u);
 elsif action='manager' and h=u then
 update public.finance_members set manager=(p->>'enabled')::boolean where household=h and id=(p->>'member')::uuid and account is not null;
 elsif action='budget' and (me.manager or h=u) then
 scope:=p->>'scope'; target:=coalesce(p->>'target',''); n:=(p->>'paise')::bigint;
 if (scope='member' and not exists(select from public.finance_members where household=h and id=target::uuid)) or
 (scope='category' and trim(target)='') or (scope='household' and target<>'') then raise exception 'Invalid budget target'; end if;
 insert into public.finance_budgets values(h,m,scope,target,n) on conflict on constraint finance_budgets_pkey do update set paise=excluded.paise;
 elsif action in ('save','delete') then
 op:=(p->>'operation')::uuid;
 select result into v from public.finance_operations where household=h and actor=u and operation=op;
 if found then return to_jsonb(v); end if;
 chosen:=(p->>'id')::uuid;
 select * into old from public.finance_entries where household=h and id=chosen;
 if old.author is not null and old.author<>u then raise exception 'Only the author can change this entry'; end if;
 if coalesce(old.version,0) is distinct from (p->>'version')::int then raise exception 'Family entry changed. Refresh before editing.'; end if;
 if action='delete' then
 if old.id is null then
 insert into public.finance_operations values(h,u,op,0); return '0'; end if;
 e:=old; e.deleted:=true;
 else
 e.household:=h; e.author:=u; e.id:=chosen; e.member:=coalesce((p->>'member')::uuid,me.id);
 if e.member<>me.id and not exists(select from public.finance_members where household=h and id=e.member and guardian=u) then raise exception 'Member not managed by you'; end if;
 e.split_payment:=case when p ? 'splitPayment' then p->>'splitPayment' else old.split_payment end;
 if e.split_payment is not null and not exists(select from public.split_expenses x join public.split_members sm on sm.id=x.paid_by_member_id and sm.group_id=x.group_id
 where x.id=e.split_payment and sm.user_id=u::text and x.created_at>=me.joined_at and round(x.total_amount*100)=(p->>'paise')::bigint and p->>'kind'='expense')
 then raise exception 'Split payment does not match'; end if;
 e.kind:=p->>'kind'; e.hidden:=coalesce((p->>'hidden')::boolean,me.hide_default);
 if e.kind='income' and not me.shares_income then raise exception 'Income sharing disabled'; end if;
 e.paise:=(p->>'paise')::bigint; e.month:=m; e.deleted:=false;
 if e.kind='transfer' then e.hidden:=false; e.recipient:=(p->>'recipient')::uuid;
 if e.recipient is null or e.recipient=e.member or not exists(select from public.finance_members fm where fm.id=e.recipient and fm.household=h and fm.participating) then raise exception 'Choose a different recipient'; end if; end if;
 if not e.hidden then e.day:=(p->>'day')::date; e.category:=left(nullif(trim(p->>'category'),''),100);
 if e.day is null or date_trunc('month',e.day)::date<>m then raise exception 'Invalid month'; end if; end if;
 end if;
 e.version:=coalesce(old.version,0)+1;
 if old.id is not null then perform public.finance_apply(old,-1); end if;
 insert into public.finance_entries select e.* on conflict on constraint finance_entries_pkey do update set
 member=excluded.member,kind=excluded.kind,paise=excluded.paise,month=excluded.month,day=excluded.day,category=excluded.category,
 hidden=excluded.hidden,split_payment=excluded.split_payment,recipient=excluded.recipient,deleted=excluded.deleted,version=excluded.version;
 perform public.finance_apply(e,1);
 insert into public.finance_operations values(h,u,op,e.version);
 else raise exception 'Action unavailable'; end if;
 update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=h;
 return coalesce(to_jsonb(e.version),'true');
end $$;

revoke all on function public.finance_apply(public.finance_entries,int),public.finance_owners(),public.family_finance(text,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.family_finance(text,uuid,jsonb) to authenticated;
-- Split posts one contribution per participating person's share. Settlements
-- never enter the spending ledger, including settlements between relatives.
create function public.finance_split_change() returns trigger
language plpgsql security definer set search_path='' as $$
declare s public.split_shares; x public.split_expenses; member_row public.finance_members; e public.finance_entries; old_e public.finance_entries;
begin
 s:=case when tg_op='DELETE' then old else new end;
 for old_e in select * from public.finance_entries where id=md5('family-split:'||s.id)::uuid and not deleted order by household loop
   perform 1 from public.finance_households where id=old_e.household for update;
   perform public.finance_apply(old_e,-1);
   update public.finance_entries set deleted=true where household=old_e.household and id=old_e.id;
   update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=old_e.household;
 end loop;
 if tg_op='DELETE' or s.share_amount<=0 then return null; end if;
 select * into x from public.split_expenses where id=s.expense_id;
 for member_row in select fm.* from public.finance_members fm join public.split_members sm on sm.user_id=fm.account::text
 where fm.participating and sm.id=s.member_id and sm.group_id=x.group_id and fm.joined_at<=x.created_at and exists
 (select from public.billing_orders o where o.user_id=fm.household and o.plan_kind='family' and public.membership_order_usable(o.id,true) and
 (fm.account=o.user_id or exists(select from public.family_seats fs where fs.order_id=o.id and fs.member_id=fm.account))) order by fm.household loop
   e.household:=member_row.household; e.member:=member_row.id; e.author:=member_row.account;
   e.id:=md5('family-split:'||s.id)::uuid; e.paise:=round(s.share_amount*100); e.kind:='expense';
   e.hidden:=member_row.hide_default; e.month:=date_trunc('month',x.created_at at time zone 'Asia/Kolkata')::date;
   e.category:=case when not e.hidden then coalesce(nullif(x.category,''),'Split expenses') end;
   e.day:=case when not e.hidden then (x.created_at at time zone 'Asia/Kolkata')::date end;
   e.deleted:=false;e.version:=1;
   perform 1 from public.finance_households where id=e.household for update;
   insert into public.finance_entries as f select e.* on conflict(household,id) do update set
   member=excluded.member,author=excluded.author,month=excluded.month,day=excluded.day,category=excluded.category,paise=excluded.paise,
   deleted=false,hidden=excluded.hidden,version=f.version+1;
   perform public.finance_apply(e,1);
   update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=e.household;
 end loop;
 return null;
end $$;
create trigger family_split_share after insert or delete or update of member_id,share_amount,expense_id on public.split_shares
for each row execute function public.finance_split_change();
revoke all on function public.finance_split_change() from public,anon,authenticated;
create unique index finance_personal_split_link on public.finance_entries(household,split_payment) where split_payment is not null and not deleted;
create index finance_split_payer_date on public.split_expenses(paid_by_member_id,created_at);
create index finance_split_member_user on public.split_members(user_id,id);
create function public.finance_restore_unlinked() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if old.split_payment is not null and new.split_payment is null and not exists(select from public.split_expenses where id=old.split_payment) then
 perform 1 from public.finance_households where id=new.household for update;
 perform public.finance_apply(new,1);
 update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=new.household;
 end if; return null;
end $$;
create trigger finance_unlinked after update of split_payment on public.finance_entries for each row execute function public.finance_restore_unlinked();
revoke all on function public.finance_restore_unlinked() from public,anon,authenticated;
-- Reproject existing shares when a placeholder is claimed or the parent
-- expense moves to a different accounting month/category.
create function public.finance_refresh_shares() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='split_members' then
   update public.split_shares set share_amount=share_amount where member_id=new.id;
 else
   update public.split_shares set share_amount=share_amount where expense_id=new.id;
 end if;
 return null;
end $$;
create trigger finance_member_claim after update of user_id on public.split_members for each row
when (old.user_id is distinct from new.user_id) execute function public.finance_refresh_shares();
create trigger finance_split_metadata after update of category,created_at on public.split_expenses for each row
when (old.category is distinct from new.category or old.created_at is distinct from new.created_at) execute function public.finance_refresh_shares();
revoke all on function public.finance_refresh_shares() from public,anon,authenticated;
create index if not exists finance_shares_by_member on public.split_shares(member_id);
create index if not exists finance_shares_by_expense on public.split_shares(expense_id);
create index finance_split_source on public.finance_entries(id);

-- Restricted maintenance operation. A household lock prevents a rebuild from
-- racing any contribution mutation. Zero drift leaves the stored totals intact.
create function public.finance_reconcile(h uuid,m date,repair boolean default false) returns boolean
language plpgsql security definer set search_path='' as $$
declare mismatch boolean;
begin
 perform 1 from public.finance_households where id=h for update;
 with expected as (select member,case when kind='refund' then 'expense' else kind end k,hidden,coalesce(category,'') c,
 sum(case when kind='refund' then -paise else paise end) amount from public.finance_entries
 where household=h and month=m and not deleted and split_payment is null and kind<>'transfer' group by 1,2,3,4
 union all select v.member,v.k,false,'',sum(e.paise) from public.finance_entries e cross join lateral
 (values(e.member,'sent'),(e.recipient,'received')) v(member,k) where e.household=h and e.month=m and not e.deleted and e.kind='transfer' group by 1,2),
 actual as (select member,kind k,hidden,category c,paise amount from public.finance_totals where household=h and month=m)
 select exists(select from expected full join actual using(member,k,hidden,c) where coalesce(expected.amount,0)<>coalesce(actual.amount,0)) into mismatch;
 if repair and mismatch then
 delete from public.finance_totals where household=h and month=m;
 insert into public.finance_totals select h,m,member,case when kind='refund' then 'expense' else kind end,hidden,coalesce(category,''),
 sum(case when kind='refund' then -paise else paise end) from public.finance_entries where household=h and month=m and not deleted and split_payment is null and kind<>'transfer' group by 3,4,5,6
 union all select h,m,v.member,v.k,false,'',sum(e.paise) from public.finance_entries e cross join lateral
 (values(e.member,'sent'),(e.recipient,'received')) v(member,k) where e.household=h and e.month=m and not e.deleted and e.kind='transfer' group by v.member,v.k;
 update public.finance_households set revision=revision+1,changed_at=clock_timestamp() where id=h;
 end if;
 return mismatch;
end $$;
revoke all on function public.finance_reconcile(uuid,date,boolean) from public,anon,authenticated;
grant execute on function public.finance_reconcile(uuid,date,boolean) to service_role;

-- Only the revision row can be subscribed to. Amounts and activity stay behind RPCs.
grant select on public.finance_households to authenticated;
create function public.finance_can_watch(h uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select from public.finance_owners() o join public.finance_members m on m.household=o where o=h and m.account=auth.uid() and m.participating)
$$;
revoke all on function public.finance_can_watch(uuid) from public,anon,authenticated;
grant execute on function public.finance_can_watch(uuid) to authenticated;
create policy finance_watch on public.finance_households for select to authenticated using(public.finance_can_watch(id));
do $$ begin
 if exists(select from pg_publication where pubname='supabase_realtime') then
 alter publication supabase_realtime add table public.finance_households;
 end if;
end $$;
commit;
