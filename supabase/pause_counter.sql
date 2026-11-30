alter table public.counters
  add column if not exists paused boolean not null default false;

create or replace function public.reject_call_on_paused_counter()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.state = 'called' and exists (
    select 1 from public.counters
    where id = new.counter_id and paused
  ) then
    raise exception 'O balcão está pausado. Retome-o antes de chamar senhas.' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists reject_call_on_paused_counter on public.tickets;
create trigger reject_call_on_paused_counter
before update of state, counter_id on public.tickets
for each row when (new.state = 'called')
execute function public.reject_call_on_paused_counter();

create or replace function public.set_counter_paused(p_paused boolean)
returns public.counters
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_profile public.profiles%rowtype;
  v_counter public.counters%rowtype;
begin
  select * into v_profile from public.profiles
  where id = (select auth.uid()) and active and role = 'attendant';
  if not found then
    raise exception 'Acesso reservado a funcionários ativos.' using errcode = '42501';
  end if;
  if v_profile.counter_id is null then
    raise exception 'Atribua um balcão ao funcionário antes de alterar a pausa.' using errcode = 'P0001';
  end if;

  select * into v_counter from public.counters
  where id = v_profile.counter_id and active
  for update;
  if not found then
    raise exception 'O balcão atribuído está inativo.' using errcode = 'P0001';
  end if;

  update public.counters set paused = p_paused
  where id = v_counter.id
  returning * into v_counter;
  return v_counter;
end;
$$;

revoke all on function public.set_counter_paused(boolean) from public, anon;
revoke all on function public.reject_call_on_paused_counter() from public, anon, authenticated;
grant execute on function public.set_counter_paused(boolean) to authenticated;

notify pgrst, 'reload schema';