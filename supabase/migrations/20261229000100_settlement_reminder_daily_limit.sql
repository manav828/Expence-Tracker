-- Enforces a server-side 1-reminder-per-day cap per (group, sender, recipient)
begin;

create table if not exists public.settlement_reminder_logs (
  id uuid default gen_random_uuid() primary key,
  group_id text not null references public.split_groups(id) on delete cascade,
  sender_user_id text not null,
  recipient_user_id text not null,
  reminder_date date not null,
  created_at timestamptz not null default now(),
  constraint uq_settlement_reminder_daily unique (
    group_id,
    sender_user_id,
    recipient_user_id,
    reminder_date
  )
);

alter table public.settlement_reminder_logs enable row level security;
revoke all on public.settlement_reminder_logs from public, anon, authenticated;
grant select, insert, delete on public.settlement_reminder_logs to service_role;

notify pgrst, 'reload schema';
commit;
