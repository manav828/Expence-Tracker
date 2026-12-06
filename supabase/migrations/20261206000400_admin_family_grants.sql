begin;
-- Complimentary Family access is separate from gateway payments and sales.
create table public.admin_family_grants (
  id uuid primary key default gen_random_uuid(),
  head_id uuid not null unique references auth.users(id) on delete cascade,
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  granted_by uuid not null references auth.users(id),
  reason text not null
);
create table public.admin_family_invitations (
  id uuid primary key default gen_random_uuid(),
  grant_id uuid not null references public.admin_family_grants(id) on delete cascade,
  email text not null,
  member_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(grant_id,email)
);
create index admin_family_invites_email on public.admin_family_invitations(email);
create index admin_family_invites_member on public.admin_family_invitations(member_id);
alter table public.admin_family_grants enable row level security;
alter table public.admin_family_invitations enable row level security;
revoke all on public.admin_family_grants,public.admin_family_invitations from public,anon,authenticated;

create function public.console_grant_family(head uuid, until_at timestamptz, reason text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.console_owner() then raise exception 'Owner access required'; end if;
 if head is null or not exists(select 1 from auth.users where id=head) then raise exception 'User not found'; end if;
 if until_at is null or until_at<=now() then raise exception 'Choose a future expiry'; end if;
 if length(trim(coalesce(reason,'')))<3 then raise exception 'Enter a reason'; end if;
 insert into public.admin_family_grants(head_id,ends_at,granted_by,reason)
 values(head,until_at,auth.uid(),trim(reason))
 on conflict(head_id) do update set starts_at=case when public.admin_family_grants.ends_at<=now() then now() else public.admin_family_grants.starts_at end, ends_at=excluded.ends_at,granted_by=excluded.granted_by,reason=excluded.reason;
 -- An explicit Free override would otherwise hide the granted features.
 delete from public.plan_overrides where user_id=head and plan='Free';
 insert into public.console_audit(actor,action,target,reason,details)
 values(auth.uid(),'family_grant',head::text,trim(reason),jsonb_build_object('until',until_at));
end $$;

create function public.console_family_invite(head uuid, member_email text, reason text)
returns void language plpgsql security definer set search_path='' as $$
declare gid uuid; address text:=lower(trim(member_email));
begin
 if not public.console_owner() then raise exception 'Owner access required'; end if;
 if length(trim(coalesce(reason,'')))<3 then raise exception 'Enter a reason'; end if;
 if address !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Enter a valid member email'; end if;
 select id into gid from public.admin_family_grants where head_id=head and ends_at>now();
 if gid is null then raise exception 'Grant Family access to the head first'; end if;
 if exists(select 1 from auth.users where id=head and lower(email)=address) then raise exception 'The head cannot be invited as a member'; end if;
 insert into public.admin_family_invitations(grant_id,email) values(gid,address) on conflict(grant_id,email) do nothing;
 insert into public.console_audit(actor,action,target,reason,details)
 values(auth.uid(),'family_invite',head::text,trim(reason),jsonb_build_object('member_email',address));
end $$;

revoke all on function public.console_grant_family(uuid,timestamptz,text), public.console_family_invite(uuid,text,text) from public,anon;
grant execute on function public.console_grant_family(uuid,timestamptz,text), public.console_family_invite(uuid,text,text) to authenticated;

-- Extend membership without creating billing orders.
create or replace function public.console_plan(uid uuid) returns text language sql stable security definer set search_path='' as $$
 select case when uid=auth.uid() or public.console_owner() then coalesce(
 (select plan from public.plan_overrides where user_id=uid and until_at>now()),
 case when exists(select 1 from public.admin_family_grants g where g.ends_at>now() and
 (g.head_id=uid or exists(select 1 from public.admin_family_invitations i where i.grant_id=g.id and i.member_id=uid)))
 or exists(select 1 from public.billing_orders o where o.user_id=uid and public.membership_order_usable(o.id,true))
 or exists(select 1 from public.family_seats s where s.member_id=uid and public.membership_order_usable(s.order_id,true))
 or exists(select 1 from public.membership_trials t where t.user_id=uid and t.ends_at>now())
 then 'Plus' else 'Free' end) end
$$;

create or replace function public.finance_owners() returns setof uuid language sql stable security definer set search_path='' as $$
 select o.user_id from public.billing_orders o where o.user_id=auth.uid() and o.plan_kind='family' and public.membership_order_usable(o.id,true)
 union select o.user_id from public.family_seats s join public.billing_orders o on o.id=s.order_id
 where s.member_id=auth.uid() and o.plan_kind='family' and public.membership_order_usable(o.id,true)
 union select g.head_id from public.admin_family_grants g where g.ends_at>now() and
 (g.head_id=auth.uid() or exists(select 1 from public.admin_family_invitations i where i.grant_id=g.id and i.member_id=auth.uid()))
$$;

alter function public.membership_family(uuid) rename to membership_family_paid;
revoke all on function public.membership_family_paid(uuid) from public,anon,authenticated;
create function public.membership_family(accept_order uuid default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); addr text; result jsonb; incoming jsonb; owned jsonb;
begin
 if uid is null then raise exception 'Sign-in required'; end if;
 select lower(email) into addr from auth.users where id=uid and email_confirmed_at is not null;
 if accept_order is not null and exists(select 1 from public.admin_family_invitations i join public.admin_family_grants g on g.id=i.grant_id
   where i.id=accept_order and i.email=addr and (i.member_id is null or i.member_id=uid) and g.ends_at>now()) then
   update public.admin_family_invitations set member_id=uid where id=accept_order;
   result:=public.membership_family_paid(null);
 else result:=public.membership_family_paid(accept_order); end if;
 select coalesce(jsonb_agg(jsonb_build_object('order',i.id,'starts',g.starts_at,'through',g.ends_at)),'[]'::jsonb) into incoming
 from public.admin_family_invitations i join public.admin_family_grants g on g.id=i.grant_id
 where i.email=addr and i.member_id is null and g.ends_at>now();
 select coalesce(jsonb_agg(jsonb_build_object('email',i.email,'accepted',i.member_id is not null,'through',g.ends_at)),'[]'::jsonb) into owned
 from public.admin_family_invitations i join public.admin_family_grants g on g.id=i.grant_id
 where g.head_id=uid and g.ends_at>now();
 return jsonb_set(jsonb_set(result,'{incoming}',coalesce(result->'incoming','[]'::jsonb)||incoming),'{owned}',coalesce(result->'owned','[]'::jsonb)||owned);
end $$;
revoke all on function public.membership_family(uuid) from public,anon;
grant execute on function public.membership_family(uuid) to authenticated;
create or replace function public.family_finance_core(action text, h uuid default null, p jsonb default '{}')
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
   union select i.member_id from public.admin_family_invitations i join public.admin_family_grants g on g.id=i.grant_id where g.head_id=h and g.ends_at>now() and i.member_id is not null
 )
 select jsonb_agg(jsonb_build_object('id',id,'name',label,'managed',guardian is not null,'mine',guardian=u,
 'active',participating and (account=h or account is null or account in (select member_id from seats)),
 'sharesIncome',shares_income,'manager',manager,'account',account) order by label,id)
 into member_list from public.finance_members where household=h;
 return jsonb_build_object('revision',(select revision from public.finance_households where id=h),'updated',(select changed_at from public.finance_households where id=h),
 'members',(select jsonb_agg(fm-'sharesIncome') from jsonb_array_elements(member_list) fm),'owner',u=h,'manager',u=h or me.manager,'me',me.id,
 'seats',(select 1+count(distinct email) from (select s.email from public.family_seats s join public.billing_orders o on o.id=s.order_id where o.user_id=h and public.membership_order_usable(o.id,true) union select i.email from public.admin_family_invitations i join public.admin_family_grants g on g.id=i.grant_id where g.head_id=h and g.ends_at>now()) seat_emails),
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

create or replace function public.console_users_filtered(
  search_text text default '', page_offset integer default 0, plan_filter text default 'All plans'
) returns table(user_id uuid,email text,plan text,joined_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.console_owner() then raise exception 'Owner access required'; end if;
  if plan_filter not in ('All plans','Free','Plus','Family') then raise exception 'Invalid plan filter'; end if;
  return query
  select candidate.id, candidate.email::text, candidate.access_plan, candidate.created_at
  from (
    select u.id, u.email, u.created_at,
      case when public.console_plan(u.id) = 'Free' then 'Free'
        when exists (select 1 from public.billing_orders o
          where o.user_id=u.id and o.plan_kind='family' and public.membership_order_usable(o.id,true))
          or exists (select 1 from public.family_seats s join public.billing_orders o on o.id=s.order_id
            where s.member_id=u.id and o.plan_kind='family' and public.membership_order_usable(o.id,true))
          or exists (select 1 from public.admin_family_grants g where g.ends_at>now() and (g.head_id=u.id or exists(select 1 from public.admin_family_invitations i where i.grant_id=g.id and i.member_id=u.id)))
        then 'Family' else 'Plus' end as access_plan
    from auth.users u
    where u.email ilike '%' || coalesce(search_text,'') || '%' or u.id::text=search_text
  ) candidate
  where plan_filter='All plans' or candidate.access_plan=plan_filter
  order by candidate.created_at desc,candidate.id
  limit 50 offset greatest(coalesce(page_offset,0),0);
end $$;
create or replace function public.finance_split_change() returns trigger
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
 (fm.account=o.user_id or exists(select from public.family_seats fs where fs.order_id=o.id and fs.member_id=fm.account))
 union all select 1 from public.admin_family_grants g where g.head_id=fm.household and g.ends_at>now()
 and (fm.account=g.head_id or exists(select 1 from public.admin_family_invitations i where i.grant_id=g.id and i.member_id=fm.account))) order by fm.household loop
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
create or replace function public.photo_paid_account(uid uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists (select from public.billing_orders o where o.user_id=uid and public.membership_order_usable(o.id,true))
      or exists (select from public.family_seats s where s.member_id=uid and public.membership_order_usable(s.order_id,true))
      or exists (select 1 from public.admin_family_grants g where g.ends_at>now() and (g.head_id=uid or exists(select 1 from public.admin_family_invitations i where i.grant_id=g.id and i.member_id=uid)))
$$;

create or replace function public.membership_photo_boost(album text, apply_boost boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  allowed boolean;
  allocation public.photo_boost_allocations;
  anniversary timestamptz;
  first_coverage timestamptz;
begin
  if not exists (select from public.billing_settings where id and enabled) then
    if apply_boost then raise exception 'Photo boosts are currently paused'; end if;
    return null;
  end if;
  if uid is null or not exists (
    select from public.split_groups where id=album and user_id=uid::text
    union all
    select from public.split_members where group_id=album and user_id=uid::text
  ) then raise exception 'Join this group to manage photo space'; end if;
  allowed := public.photo_paid_account(uid);
  if allowed then
    select min(o.access_from) into first_coverage from public.billing_orders o
    where o.access_from<=now() and public.membership_order_usable(o.id,false)
      and (o.user_id=uid or exists (select from public.family_seats s where s.order_id=o.id and s.member_id=uid));
    select least(first_coverage, (select min(g.starts_at) from public.admin_family_grants g where g.ends_at>now() and (g.head_id=uid or exists(select 1 from public.admin_family_invitations i where i.grant_id=g.id and i.member_id=uid)))) into first_coverage;
    anniversary := first_coverage + make_interval(years => extract(year from age(now(),first_coverage))::int);
  end if;
  if apply_boost then
    if not allowed then raise exception 'An active paid membership is required'; end if;
    perform pg_advisory_xact_lock(hashtextextended(uid::text, 892740));
    perform pg_advisory_xact_lock(hashtextextended(album, 892741));
    insert into public.photo_boost_allocations values (uid,anniversary,0) on conflict(user_id) do nothing;
    update public.photo_boost_allocations set starts_at=anniversary, used=0
      where user_id=uid and starts_at+interval '1 year'<=anniversary;
    update public.photo_boost_allocations set used=used+1 where user_id=uid and used<5;
    if not found then raise exception 'You have used your five included boosts'; end if;
    if exists (select from public.group_photo_boosts where group_id=album and ends_at>now()) then
      raise exception 'This group already has an active boost';
    end if;
    insert into public.group_photo_boosts(group_id,user_id,ends_at) values(album,uid,now()+interval '48 hours');
  end if;
  select * into allocation from public.photo_boost_allocations where user_id=uid;
  return jsonb_build_object(
    'capacityBytes', public.photo_capacity_bytes(album),
    'usedBytes', (select coalesce(sum(file_size_bytes),0) from public.split_group_photos where group_id=album and expires_at>now()),
    'remaining', case when allowed then
      case when allocation.starts_at+interval '1 year'>anniversary then 5-allocation.used else 5 end else 0 end,
    'endsAt', (select max(ends_at) from public.group_photo_boosts where group_id=album and ends_at>now())
  );
end $$;


-- Changing or removing an override also ends an existing complimentary family grant.
alter function public.console_action(text,jsonb) rename to console_action_original;
revoke all on function public.console_action_original(text,jsonb) from public,anon,authenticated;
create function public.console_action(kind text,item jsonb) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.console_owner() then raise exception 'Owner access required'; end if;
 perform public.console_action_original(kind,item);
 if kind in ('access','restore') then
   update public.admin_family_grants set ends_at=least(ends_at,now()) where head_id=(item->>'id')::uuid;
 end if;
end $$;
revoke all on function public.console_action(text,jsonb) from public,anon;
grant execute on function public.console_action(text,jsonb) to authenticated;

commit;
