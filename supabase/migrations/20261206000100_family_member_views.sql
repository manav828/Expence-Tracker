begin;

-- A member must opt in before their individual shared ledger can be viewed.
-- Hidden entries remain excluded regardless of this preference.
alter table public.finance_members
  add column individual_view_enabled boolean not null default false,
  add column individual_view_from date;

create index finance_member_visible_period
  on public.finance_entries(household, member, day desc, id desc)
  where not hidden and not deleted and split_payment is null;

alter function public.family_finance(text, uuid, jsonb) rename to family_finance_shared;
revoke all on function public.family_finance_shared(text, uuid, jsonb) from public, anon, authenticated, service_role;

create function public.family_finance(action text, h uuid default null, p jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  me public.finance_members;
  target public.finance_members;
  summary jsonb;
  result jsonb;
  start_day date;
  end_day date;
  cutoff date;
  records jsonb;
begin
  if action not in ('individual_settings', 'individual_members', 'individual_period') then
    result := public.family_finance_shared(action, h, p);
    if action in ('leave','join') then
      update public.finance_members set individual_view_enabled=false, individual_view_from=null
        where household=h and account=auth.uid();
    end if;
    return result;
  end if;
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  -- Reuse the existing subscription, membership and archive checks.
  summary := public.family_finance_shared('summary', h, '{}'::jsonb);
  select * into strict me from public.finance_members
    where household=h and account=auth.uid() and participating;

  if action='individual_settings' then
    if not exists(select 1 from public.finance_owners() owner where owner=h) then
      raise exception 'Family history is read only';
    end if;
    if not (p ? 'enabled') or jsonb_typeof(p->'enabled') <> 'boolean' then
      raise exception 'Invalid sharing preference';
    end if;
    if (p->>'enabled')::boolean and coalesce(p->>'history','') not in ('from_today','available_history') then
      raise exception 'Choose a sharing period';
    end if;
    update public.finance_members set
      individual_view_enabled=(p->>'enabled')::boolean,
      individual_view_from=case when not (p->>'enabled')::boolean then null
        when p->>'history'='from_today' then
          case when individual_view_enabled and individual_view_from is not null then individual_view_from
          else (now() at time zone 'Asia/Kolkata')::date end
        else null end
      where household=h and id=me.id and account=auth.uid();
    update public.finance_households set revision=revision+1, changed_at=clock_timestamp() where id=h;
    return jsonb_build_object('enabled',(p->>'enabled')::boolean);
  end if;

  if action='individual_members' then
    return coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'name',m.label,
      'enabled',m.individual_view_enabled,'from',m.individual_view_from,'mine',m.id=me.id)
      order by m.label, m.id) from public.finance_members m
      where m.household=h and m.participating and m.account is not null), '[]'::jsonb);
  end if;

  select * into target from public.finance_members
    where household=h and id=(p->>'member')::uuid and participating and account is not null;
  if target.id is null or target.id=me.id or not target.individual_view_enabled then
    raise exception 'Member view unavailable';
  end if;
  start_day := (p->>'start')::date;
  end_day := (p->>'end')::date;
  if start_day is null or end_day is null or end_day<start_day or end_day>start_day+interval '25 years' then
    raise exception 'Invalid date range';
  end if;
  cutoff := coalesce(target.individual_view_from, '-infinity'::date);
  records := coalesce((select jsonb_agg(to_jsonb(a) order by day desc,id desc) from (
    select id, author, member, recipient, day, kind, paise, category, note, payment_method, receipt_url, occurred_at, version,
      exists(select from public.split_shares ss where md5('family-split:'||ss.id)::uuid=finance_entries.id) as source_split
    from public.finance_entries where household=h and member=target.id and not hidden and not deleted
      and split_payment is null and day between greatest(start_day,cutoff) and end_day
      and (p->>'cursor' is null or (day,id)<((p->>'cursor_day')::date,(p->>'cursor')::uuid))
    order by day desc,id desc limit 25
  ) a),'[]'::jsonb);
  if coalesce((p->>'ledger_only')::boolean,false) then return jsonb_build_object('ledger',records); end if;
  -- Individual analytics use only visible daily summaries, never hidden totals.
  result := jsonb_build_object('members',summary->'members','me',summary->'me','manager',false,'owner',false,'budgets','[]'::jsonb);
  return jsonb_build_object('summary',result,
    'daily',coalesce((select jsonb_agg(to_jsonb(a)) from (
      select day,kind,category,sum(paise) paise,sum(quantity) quantity
      from public.finance_daily where household=h and member=target.id
        and day between greatest(start_day,cutoff) and end_day
      group by day,kind,category having sum(quantity)>0
    ) a),'[]'::jsonb), 'private','[]'::jsonb, 'ledger',records);
end $$;

revoke all on function public.family_finance(text,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.family_finance(text,uuid,jsonb) to authenticated;
commit;
