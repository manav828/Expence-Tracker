begin;
-- Admin-assigned seats grant plan access immediately. They do not join Family
-- Finance or enable any transaction sharing; the user controls those choices.
create function public.console_family_add_member(head uuid, member_email text, reason text)
returns void language plpgsql security definer set search_path='' as $$
declare gid uuid; member_uuid uuid; paid_order uuid; paid_subscription uuid; address text:=lower(trim(member_email));
begin
 if not public.console_owner() then raise exception 'Owner access required'; end if;
 if length(trim(coalesce(reason,'')))<3 then raise exception 'Enter a reason'; end if;
 if address is null or address !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Enter a valid member email'; end if;
 select g.id into gid from public.admin_family_grants g where g.head_id=head and g.ends_at>now();
 if gid is null then
   select o.id,o.subscription_id into paid_order,paid_subscription
   from public.billing_orders o where o.user_id=head and o.plan_kind='family'
     and public.membership_order_usable(o.id,true)
   order by o.access_until desc,o.id desc limit 1;
   if paid_order is null then raise exception 'Select a user who is the head of an active Family plan'; end if;
 end if;
 select u.id into member_uuid from auth.users u where lower(u.email)=address and u.email_confirmed_at is not null;
 if member_uuid is null then raise exception 'No verified account found for this email'; end if;
 if member_uuid=head then raise exception 'The Family head is already included'; end if;
 if gid is not null then
   insert into public.admin_family_invitations(grant_id,email,member_id)
   values(gid,address,member_uuid)
   on conflict(grant_id,email) do update set member_id=excluded.member_id;
 else
   -- A courtesy seat does not change the customer's recurring price.
   insert into public.family_seats(order_id,email,member_id,subscription_id)
   values(paid_order,address,member_uuid,paid_subscription)
   on conflict(order_id,email) do update set member_id=excluded.member_id,subscription_id=excluded.subscription_id;
 end if;
 -- A Free override would prevent the new Family plan from taking effect.
 delete from public.plan_overrides where user_id=member_uuid and plan='Free';
 insert into public.console_audit(actor,action,target,reason,details)
 values(auth.uid(),'family_add_member',head::text,trim(reason),jsonb_build_object('member_id',member_uuid,'member_email',address));
end $$;
revoke all on function public.console_family_add_member(uuid,text,text) from public,anon;
grant execute on function public.console_family_add_member(uuid,text,text) to authenticated;
commit;
