-- Habit sheet: your own columns on habits (like "Area", "Priority" or "Cue"),
-- shown in the habit table and used to group the board.

create table public.habit_properties (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 30),
  -- text: a short note. number: a number. select: one of `options`. checkbox: yes or no.
  type text not null check (type in ('text', 'number', 'select', 'checkbox')),
  -- The choices for a select column, in order.
  options text[] not null default '{}' check (
    cardinality(options) <= 12
    and array_position(options, null) is null
    and (type = 'select' or cardinality(options) = 0)
  ),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

create index habit_properties_user on public.habit_properties (user_id, sort_order);

-- Up to 8 columns each.
create or replace function public.check_habit_property()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if (select count(*) from public.habit_properties p where p.user_id = new.user_id) >= 8 then
    raise exception 'You can have up to 8 columns';
  end if;
  return new;
end;
$$;

create trigger habit_properties_limit before insert on public.habit_properties
  for each row execute function public.check_habit_property();

alter table public.habit_properties enable row level security;
create policy "own habit properties" on public.habit_properties
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.habit_properties to authenticated;

-- Each habit's values, keyed by property id: {"<id>": "Health", "<id>": 3, "<id>": true}.
alter table public.habits
  add column props jsonb not null default '{}'::jsonb
    check (jsonb_typeof(props) = 'object' and pg_column_size(props) <= 4096);
