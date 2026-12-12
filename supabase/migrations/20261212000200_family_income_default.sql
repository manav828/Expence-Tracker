begin;

-- New auto-enrolled members contribute both income and expenses.
alter table public.finance_members alter column shares_income set default true;

-- Older join clients may still send false. Leave and unlink must still work.
create or replace function public.family_income_on_join()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.participating and new.account is not null then
    if tg_op = 'INSERT' then
      new.shares_income := true;
    elsif not old.participating or old.account is distinct from new.account then
      new.shares_income := true;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists family_income_on_join on public.finance_members;
create trigger family_income_on_join before insert or update of participating, account
on public.finance_members for each row execute function public.family_income_on_join();

notify pgrst,'reload schema';
commit;
