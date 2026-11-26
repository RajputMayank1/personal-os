-- More money: subscriptions (flagged recurring payments), savings goals, debts with
-- a payoff plan, other assets, and a monthly net worth history.

alter table public.recurring_rules add column is_subscription boolean not null default false;

create table public.savings_goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  emoji text check (char_length(emoji) <= 8),
  target_amount numeric(14, 2) not null check (target_amount > 0 and target_amount < 1e12),
  saved_amount numeric(14, 2) not null default 0 check (saved_amount >= 0 and saved_amount < 1e12),
  target_date date,
  done_at timestamptz,
  created_at timestamptz not null default now()
);
create index savings_goals_user on public.savings_goals (user_id);

create table public.debts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  kind text not null default 'loan' check (kind in ('home_loan', 'car_loan', 'personal_loan', 'education_loan', 'credit_card', 'loan', 'other')),
  balance numeric(14, 2) not null check (balance >= 0 and balance < 1e12),
  -- Yearly interest rate in percent.
  interest_rate numeric(5, 2) not null default 0 check (interest_rate between 0 and 100),
  min_payment numeric(14, 2) not null default 0 check (min_payment >= 0 and min_payment < 1e12),
  note text check (char_length(note) <= 300),
  created_at timestamptz not null default now()
);
create index debts_user on public.debts (user_id);

create table public.assets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  kind text not null default 'other' check (kind in ('property', 'vehicle', 'gold', 'investment', 'retirement', 'other')),
  value numeric(14, 2) not null check (value >= 0 and value < 1e12),
  updated_on date not null default current_date,
  created_at timestamptz not null default now()
);
create index assets_user on public.assets (user_id);

-- One row per month, refreshed whenever you open Net worth that month.
create table public.net_worth_snapshots (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  month date not null check (extract(day from month) = 1),
  assets numeric(14, 2) not null,
  liabilities numeric(14, 2) not null,
  primary key (user_id, month)
);

alter table public.savings_goals enable row level security;
alter table public.debts enable row level security;
alter table public.assets enable row level security;
alter table public.net_worth_snapshots enable row level security;
create policy "own savings goals" on public.savings_goals for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own debts" on public.debts for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own assets" on public.assets for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own net worth" on public.net_worth_snapshots for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.savings_goals, public.debts, public.assets, public.net_worth_snapshots to authenticated;
