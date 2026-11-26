-- Nutrition: meals (with optional AI estimates), caffeine and alcohol,
-- fasting windows, a grocery list and the pantry.

create table public.meals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  eaten_on date not null,
  meal text not null default 'snack' check (meal in ('breakfast', 'lunch', 'dinner', 'snack')),
  description text not null check (char_length(description) between 1 and 200),
  calories integer check (calories between 0 and 10000),
  protein_g numeric(6, 1) check (protein_g between 0 and 1000),
  carbs_g numeric(6, 1) check (carbs_g between 0 and 1000),
  fat_g numeric(6, 1) check (fat_g between 0 and 1000),
  -- Where the numbers came from: typed in, or an AI estimate you checked.
  source text not null default 'manual' check (source in ('manual', 'ai_photo', 'ai_text')),
  created_at timestamptz not null default now()
);
create index meals_user_day on public.meals (user_id, eaten_on);

create table public.drinks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  drunk_on date not null,
  -- Local time it was drunk, for "caffeine after 2 pm".
  drunk_at time,
  kind text not null check (kind in ('caffeine', 'alcohol')),
  label text not null check (char_length(label) between 1 and 60),
  caffeine_mg smallint check (caffeine_mg between 0 and 2000),
  -- Standard drinks (10 g of pure alcohol each).
  alcohol_units numeric(4, 1) check (alcohol_units between 0 and 50),
  created_at timestamptz not null default now(),
  check ((kind = 'caffeine' and caffeine_mg is not null and alcohol_units is null)
      or (kind = 'alcohol' and alcohol_units is not null and caffeine_mg is null))
);
create index drinks_user_day on public.drinks (user_id, drunk_on);

create table public.fasts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  started_at timestamptz not null,
  ended_at timestamptz,
  target_hours smallint not null default 16 check (target_hours between 1 and 168),
  created_at timestamptz not null default now(),
  check (ended_at is null or ended_at > started_at)
);
-- Only one fast running at a time.
create unique index fasts_one_open on public.fasts (user_id) where ended_at is null;
create index fasts_user_start on public.fasts (user_id, started_at desc);

create table public.grocery_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  quantity text check (char_length(quantity) <= 30),
  done boolean not null default false,
  done_at timestamptz,
  created_at timestamptz not null default now()
);
create index grocery_user on public.grocery_items (user_id, done);

create table public.pantry_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  quantity numeric(8, 2) not null default 1 check (quantity between 0 and 100000),
  unit text check (char_length(unit) <= 15),
  -- Running low at or below this amount. Null: don't warn.
  low_at numeric(8, 2) check (low_at between 0 and 100000),
  expires_on date,
  created_at timestamptz not null default now()
);
create index pantry_user on public.pantry_items (user_id);

alter table public.meals enable row level security;
alter table public.drinks enable row level security;
alter table public.fasts enable row level security;
alter table public.grocery_items enable row level security;
alter table public.pantry_items enable row level security;
create policy "own meals" on public.meals for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own drinks" on public.drinks for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own fasts" on public.fasts for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own grocery items" on public.grocery_items for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own pantry items" on public.pantry_items for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.meals, public.drinks, public.fasts, public.grocery_items, public.pantry_items to authenticated;

-- Daily food goals (null: no goal).
alter table public.user_settings
  add column calorie_goal integer check (calorie_goal between 500 and 10000),
  add column protein_goal_g smallint check (protein_goal_g between 10 and 500),
  add column caffeine_limit_mg smallint not null default 400 check (caffeine_limit_mg between 0 and 2000),
  add column caffeine_cutoff time default '14:00';
