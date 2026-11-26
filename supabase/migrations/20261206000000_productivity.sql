-- Productivity: time tracking and focus sessions, goals with key results (OKRs).

create table public.time_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  label text not null check (char_length(label) between 1 and 60),
  started_at timestamptz not null,
  ended_at timestamptz,
  -- Deep work: focused, no distractions. Counted towards the deep-work goal.
  deep boolean not null default false,
  -- Focus sessions have a planned length (Pomodoro-style); plain timers don't.
  planned_min smallint check (planned_min between 1 and 480),
  goal_id uuid,
  note text check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  check (ended_at is null or ended_at > started_at),
  check (ended_at is null or ended_at - started_at <= interval '24 hours')
);
-- Only one timer running at a time.
create unique index time_entries_one_open on public.time_entries (user_id) where ended_at is null;
create index time_entries_user_start on public.time_entries (user_id, started_at desc);

create table public.goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 100),
  why text check (char_length(why) <= 300),
  area text not null default 'personal' check (area in ('health', 'money', 'career', 'learning', 'relationships', 'personal')),
  target_date date,
  status text not null default 'active' check (status in ('active', 'done', 'dropped')),
  done_at timestamptz,
  created_at timestamptz not null default now()
);
create index goals_user on public.goals (user_id, status);

create table public.key_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  goal_id uuid not null references public.goals (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 100),
  start_value numeric(12, 2) not null default 0,
  target_value numeric(12, 2) not null,
  current_value numeric(12, 2) not null default 0,
  unit text check (char_length(unit) <= 15),
  created_at timestamptz not null default now(),
  check (target_value <> start_value)
);
create index key_results_goal on public.key_results (goal_id);

alter table public.time_entries
  add constraint time_entries_goal_fk foreign key (goal_id) references public.goals (id) on delete set null;

alter table public.time_entries enable row level security;
alter table public.goals enable row level security;
alter table public.key_results enable row level security;
create policy "own time entries" on public.time_entries for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and (goal_id is null or exists (select 1 from public.goals g where g.id = goal_id and g.user_id = auth.uid())));
create policy "own goals" on public.goals for all using (user_id = auth.uid()) with check (user_id = auth.uid());
-- A key result must belong to one of your own goals.
create policy "own key results" on public.key_results for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and exists (select 1 from public.goals g where g.id = goal_id and g.user_id = auth.uid()));
grant select, insert, update, delete on public.time_entries, public.goals, public.key_results to authenticated;

alter table public.user_settings
  add column deep_work_goal_min smallint not null default 120 check (deep_work_goal_min between 0 and 960);
