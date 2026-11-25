-- Habits: things you want to do (or stop doing) on certain days, with
-- streaks, streak freezes, pause days and reasons for skipping.

create table public.habits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  emoji text check (char_length(emoji) <= 8),
  -- build: do it ("Read 10 pages"). quit: stay away from it ("No smoking").
  kind text not null default 'build' check (kind in ('build', 'quit')),
  -- Days it's due, as bits: 1 = Sunday, 2 = Monday ... 64 = Saturday. 127 = every day.
  days smallint not null default 127 check (days between 1 and 127),
  start_date date not null default current_date,
  archived boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

create index habits_user on public.habits (user_id) where not archived;

create table public.habit_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  habit_id uuid not null,
  log_date date not null,
  -- done: did it. freeze: missed, but a freeze keeps the streak.
  -- pause: a planned break (sick, travel); keeps the streak. skip: missed, with a reason.
  status text not null check (status in ('done', 'freeze', 'pause', 'skip')),
  reason text check (reason in ('sick', 'travel', 'busy', 'rest', 'forgot', 'other')),
  created_at timestamptz not null default now(),
  foreign key (habit_id, user_id) references public.habits (id, user_id) on delete cascade,
  unique (habit_id, log_date),
  check (reason is null or status in ('skip', 'pause'))
);

create index habit_logs_user_date on public.habit_logs (user_id, log_date);

-- Two freezes per habit per calendar month; nothing but pauses in the future.
create or replace function public.check_habit_log()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.status <> 'pause' and new.log_date > current_date + 1 then
    raise exception 'You can only log today or earlier';
  end if;
  if new.status = 'pause' and new.log_date > current_date + 90 then
    raise exception 'Pauses can be up to 90 days ahead';
  end if;
  if new.status = 'freeze' and (
    select count(*) from public.habit_logs l
    where l.habit_id = new.habit_id and l.status = 'freeze' and l.id <> new.id
      and date_trunc('month', l.log_date) = date_trunc('month', new.log_date)
  ) >= 2 then
    raise exception 'No streak freezes left this month';
  end if;
  return new;
end;
$$;

create trigger habit_logs_check before insert or update on public.habit_logs
  for each row execute function public.check_habit_log();

alter table public.habits enable row level security;
alter table public.habit_logs enable row level security;

create policy "own habits" on public.habits
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own habit logs" on public.habit_logs
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select, insert, update, delete on public.habits, public.habit_logs to authenticated;
