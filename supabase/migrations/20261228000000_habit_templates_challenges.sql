-- Habit challenges (guided 21 or 30-day plans that add habits in phases) and
-- richer habits: a colour, a time of day, a daily goal, and what the habit
-- costs (quit) or saves (build) you each day it's done.

create table public.habit_challenges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  -- Which plan, from the app's own list (src/lib/habits/templates.ts).
  slug text not null check (slug ~ '^[a-z0-9-]{1,40}$'),
  start_date date not null,
  -- active: running. done: reached the last day. left: stopped early.
  status text not null default 'active' check (status in ('active', 'done', 'left')),
  ended_on date,
  created_at timestamptz not null default now(),
  unique (id, user_id),
  check ((status = 'active') = (ended_on is null))
);

-- One run of each plan at a time.
create unique index habit_challenges_one_active on public.habit_challenges (user_id, slug) where status = 'active';

alter table public.habit_challenges enable row level security;
create policy "own habit challenges" on public.habit_challenges
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.habit_challenges to authenticated;

alter table public.habits
  add column color text check (color in ('rose', 'orange', 'amber', 'lime', 'green', 'teal', 'sky', 'blue', 'violet', 'pink')),
  add column time_of_day text not null default 'any' check (time_of_day in ('any', 'morning', 'afternoon', 'evening')),
  add column goal_value numeric check (goal_value > 0 and goal_value <= 100000),
  add column goal_unit text check (char_length(goal_unit) between 1 and 16),
  -- Money a day: saved by staying clean (quit) or by doing it (build, e.g. cooking at home).
  add column money_per_day numeric check (money_per_day >= 0 and money_per_day <= 1000000),
  add column challenge_id uuid,
  add constraint habits_challenge_fk foreign key (challenge_id, user_id)
    references public.habit_challenges (id, user_id) on delete set null (challenge_id),
  add constraint habits_goal_pair check ((goal_value is null) = (goal_unit is null));

create index habits_challenge on public.habits (challenge_id) where challenge_id is not null;
