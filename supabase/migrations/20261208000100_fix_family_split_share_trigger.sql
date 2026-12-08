begin;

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
 (select 1 from public.billing_orders o where o.user_id=fm.household and o.plan_kind='family' and public.membership_order_usable(o.id,true) and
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

commit;
