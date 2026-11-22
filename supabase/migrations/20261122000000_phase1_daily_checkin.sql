-- Phase 1: daily check-in
-- Every table belongs to a user and is protected by row-level security.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- profiles: one per user
-- ---------------------------------------------------------------------------

create table public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  display_name text check (char_length(display_name) <= 80),
  timezone text not null default 'Asia/Kolkata',
  currency char(3) not null default 'INR' check (currency ~ '^[A-Z]{3}$'),
  week_start smallint not null default 1 check (week_start between 0 and 6),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- user_settings: module switches and preferences
-- ---------------------------------------------------------------------------

create table public.user_settings (
  user_id uuid primary key references auth.users (id) on delete cascade,
  enabled_modules text[] not null default array['checkin', 'money']::text[],
  theme text not null default 'system' check (theme in ('system', 'light', 'dark')),
  checkin_reminder_time time default '21:30',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger user_settings_updated_at before update on public.user_settings
  for each row execute function public.set_updated_at();

-- Create profile + settings automatically on sign-up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (user_id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', split_part(new.email, '@', 1)))
  on conflict do nothing;
  insert into public.user_settings (user_id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- daily_entries: one record per user per local date
-- ---------------------------------------------------------------------------

create table public.daily_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  entry_date date not null,
  mood smallint check (mood between 1 and 5),
  energy smallint check (energy between 1 and 5),
  stress smallint check (stress between 1 and 5),
  bedtime time,            -- when you went to bed the night before
  wake_time time,          -- when you woke up on entry_date
  sleep_quality smallint check (sleep_quality between 1 and 5),
  water_ml integer check (water_ml between 0 and 20000),
  steps integer check (steps between 0 and 200000),
  top_focus text check (char_length(top_focus) <= 200),
  went_well text check (char_length(went_well) <= 4000),
  could_improve text check (char_length(could_improve) <= 4000),
  grateful_for text check (char_length(grateful_for) <= 4000),
  note text check (char_length(note) <= 10000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, entry_date)
);

create index daily_entries_user_date on public.daily_entries (user_id, entry_date desc);

create trigger daily_entries_updated_at before update on public.daily_entries
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- tasks (phase 1 uses only the "top 3 for today" slice)
-- ---------------------------------------------------------------------------

create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  notes text check (char_length(notes) <= 4000),
  status text not null default 'not_started'
    check (status in ('not_started', 'in_progress', 'completed', 'deferred', 'cancelled')),
  priority smallint not null default 2 check (priority between 1 and 4),
  focus_date date,         -- the day this task is one of your top 3
  due_date date,
  estimate_min integer check (estimate_min >= 0),
  actual_min integer check (actual_min >= 0),
  completed_at timestamptz,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((status = 'completed') = (completed_at is not null))
);

create index tasks_user_focus on public.tasks (user_id, focus_date) where deleted_at is null;
create index tasks_user_due on public.tasks (user_id, due_date) where deleted_at is null;

create trigger tasks_updated_at before update on public.tasks
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- accounts
-- ---------------------------------------------------------------------------

create table public.accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  type text not null check (type in ('bank', 'cash', 'card', 'wallet', 'investment', 'loan', 'other')),
  currency char(3) not null default 'INR' check (currency ~ '^[A-Z]{3}$'),
  opening_balance numeric(14, 2) not null default 0,
  archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, name),
  unique (id, user_id)     -- lets transactions prove the account is theirs
);

create trigger accounts_updated_at before update on public.accounts
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- transactions
-- Transfers move money between your own accounts and are never income or
-- expense. Amounts are always positive; the type says which way it goes.
-- ---------------------------------------------------------------------------

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  occurred_on date not null,
  amount numeric(14, 2) not null check (amount > 0),
  type text not null check (type in ('income', 'expense', 'transfer')),
  category text check (char_length(category) <= 40),
  account_id uuid not null,
  to_account_id uuid,
  payment_method text check (payment_method in ('upi', 'cash', 'debit_card', 'credit_card', 'net_banking', 'wallet', 'other')),
  description text check (char_length(description) <= 200),
  notes text check (char_length(notes) <= 2000),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (account_id, user_id) references public.accounts (id, user_id),
  foreign key (to_account_id, user_id) references public.accounts (id, user_id),
  check (
    (type = 'transfer' and to_account_id is not null and to_account_id <> account_id and category is null)
    or (type <> 'transfer' and to_account_id is null and category is not null)
  )
);

create index transactions_user_date on public.transactions (user_id, occurred_on desc) where deleted_at is null;

create trigger transactions_updated_at before update on public.transactions
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Row-level security: each user sees and changes only their own rows.
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.user_settings enable row level security;
alter table public.daily_entries enable row level security;
alter table public.tasks enable row level security;
alter table public.accounts enable row level security;
alter table public.transactions enable row level security;

create policy "own profile" on public.profiles
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own settings" on public.user_settings
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own daily entries" on public.daily_entries
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own tasks" on public.tasks
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own accounts" on public.accounts
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own transactions" on public.transactions
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select, insert, update, delete on
  public.profiles, public.user_settings, public.daily_entries,
  public.tasks, public.accounts, public.transactions
to authenticated;
