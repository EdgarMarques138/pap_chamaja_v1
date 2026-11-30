alter table public.tickets enable row level security;

grant select on public.tickets to anon, authenticated;

drop policy if exists "public can read queue tickets" on public.tickets;
create policy "public can read queue tickets" on public.tickets
  for select to anon
  using (state in ('waiting', 'called', 'serving', 'done'));

notify pgrst, 'reload schema';
