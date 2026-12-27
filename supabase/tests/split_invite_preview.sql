begin;
insert into public.split_groups(id,name,created_by,invite_code)
values ('qa-invite-preview','Trip','Creator','ABCDEF12');
insert into public.split_members(id,group_id,user_id,name)
values ('qa-sender','qa-invite-preview','00000000-0000-0000-0000-000000000001','Ria');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
select set_config('qa.code',public.split_share_code('qa-invite-preview'),true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
do $$
declare
  code text := current_setting('qa.code');
  preview jsonb := public.split_invite_preview(code);
begin
  assert code ~ '^Z[A-Z0-9]{7}$';
  assert preview->>'inviter'='Ria' and preview->>'name'='Trip';
  assert public.split_invite_preview('ABCDEF12')->>'inviter' is null;
  assert public.split_invite_preview('BAD') is null;
  assert public.join_split_group_by_invite(code,'Guest')->>'id'='qa-invite-preview';
end; $$;
reset role;
delete from public.split_members where id='qa-sender';
set local role authenticated;
do $$
begin
  assert public.split_invite_preview(current_setting('qa.code')) is null;
  perform public.join_split_group_by_invite(current_setting('qa.code'),'Guest');
  raise exception 'Revoked invite still works';
exception when no_data_found then null;
end; $$;
rollback;
