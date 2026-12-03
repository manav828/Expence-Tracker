-- Older deployments may have created user_expenses without this column.
alter table public.user_expenses
  add column if not exists type text not null default 'expense'
  check (type in ('expense', 'income'));

notify pgrst, 'reload schema';
