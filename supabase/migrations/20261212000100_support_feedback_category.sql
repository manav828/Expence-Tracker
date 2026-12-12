alter table public.support_tickets
  add column if not exists category text not null default 'Issue'
  check (category in ('Issue', 'Suggestion'));

grant insert(category) on public.support_tickets to authenticated;
