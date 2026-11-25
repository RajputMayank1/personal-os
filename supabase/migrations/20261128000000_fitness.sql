-- Fitness goals: what you want to achieve by when, and the workouts you did.
-- The exercise plan itself is built in the app from a built-in library, so
-- only the goal settings and the days you trained are stored.

create table public.fitness_goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  goal_text text not null check (char_length(goal_text) between 1 and 200),
  category text not null check (category in ('lose_weight', 'strength', 'stamina', 'core', 'flexibility', 'posture', 'calm')),
  level text not null check (level in ('beginner', 'intermediate', 'advanced')),
  days_per_week smallint not null check (days_per_week between 2 and 7),
  minutes smallint not null check (minutes in (10, 20, 30, 45)),
  start_date date not null,
  end_date date not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (id, user_id),
  check (end_date >= start_date and end_date - start_date <= 365)
);

-- One active goal at a time.
create unique index fitness_goals_one_active on public.fitness_goals (user_id) where active;

create table public.workout_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  goal_id uuid not null,
  done_on date not null,
  created_at timestamptz not null default now(),
  foreign key (goal_id, user_id) references public.fitness_goals (id, user_id) on delete cascade,
  unique (goal_id, done_on)
);

create index workout_logs_user_date on public.workout_logs (user_id, done_on);

alter table public.fitness_goals enable row level security;
alter table public.workout_logs enable row level security;

create policy "own fitness goals" on public.fitness_goals
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own workout logs" on public.workout_logs
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select, insert, update, delete on public.fitness_goals, public.workout_logs to authenticated;
