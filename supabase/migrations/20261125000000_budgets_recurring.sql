-- Phase 2a: budgets and recurring bills

-- ---------------------------------------------------------------------------
-- budgets: a standing monthly limit, per category or overall (category null)
-- ---------------------------------------------------------------------------

create table public.budgets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  category text check (char_length(category) between 1 and 40),   -- null = all spending
  monthly_limit numeric(14, 2) not null check (monthly_limit > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One budget per category, and one overall budget, per user.
create unique index budgets_user_category on public.budgets (user_id, coalesce(category, ''));

create trigger budgets_updated_at before update on public.budgets
  for each row execute function public.set_updated_at();

alter table public.profiles
  add column monthly_savings_target numeric(14, 2) check (monthly_savings_target >= 0);

-- ---------------------------------------------------------------------------
-- recurring_rules: rent, EMIs, subscriptions, salary...
-- ---------------------------------------------------------------------------

create table public.recurring_rules (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  type text not null check (type in ('income', 'expense', 'transfer')),
  amount numeric(14, 2) not null check (amount > 0),
  category text check (char_length(category) <= 40),
  account_id uuid not null,
  to_account_id uuid,
  payment_method text check (payment_method in ('upi', 'cash', 'debit_card', 'credit_card', 'net_banking', 'wallet', 'other')),
  frequency text not null check (frequency in ('weekly', 'monthly', 'yearly')),
  -- For monthly/yearly: the day it falls on (29-31 move to the month's last day when needed).
  anchor_day smallint not null check (anchor_day between 1 and 31),
  next_due date not null,
  end_date date,
  -- true: add the transaction on its due date. false: only remind; you confirm it.
  auto_add boolean not null default true,
  paused boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (account_id, user_id) references public.accounts (id, user_id),
  foreign key (to_account_id, user_id) references public.accounts (id, user_id),
  unique (id, user_id),
  check (
    (type = 'transfer' and to_account_id is not null and to_account_id <> account_id and category is null)
    or (type <> 'transfer' and to_account_id is null and category is not null)
  )
);

create index recurring_rules_due on public.recurring_rules (user_id, next_due) where not paused;

create trigger recurring_rules_updated_at before update on public.recurring_rules
  for each row execute function public.set_updated_at();

-- Transactions remember which rule made them; one per rule per date, so
-- running the generator twice can never double-count.
alter table public.transactions
  add column recurring_rule_id uuid,
  add foreign key (recurring_rule_id, user_id) references public.recurring_rules (id, user_id) on delete set null (recurring_rule_id);

create unique index transactions_rule_date on public.transactions (recurring_rule_id, occurred_on)
  where recurring_rule_id is not null;

-- ---------------------------------------------------------------------------
-- The date after `d` for a rule, keeping month-end anchors (31st → 30th/28th/29th).
-- ---------------------------------------------------------------------------

create or replace function public.recurring_next_date(d date, frequency text, anchor_day int)
returns date
language sql
immutable
as $$
  select case frequency
    when 'weekly' then d + 7
    else (
      with m as (
        select (date_trunc('month', d) + case frequency when 'monthly' then interval '1 month' else interval '1 year' end)::date as first
      )
      select first + (least(anchor_day, extract(day from (first + interval '1 month' - interval '1 day'))::int) - 1)
      from m
    )
  end
$$;

-- ---------------------------------------------------------------------------
-- Adds every auto-add transaction that has come due up to p_today for the
-- calling user, and moves each rule's next_due forward. Safe to run any number
-- of times. Runs with the caller's rights, so RLS applies.
-- Returns the transactions it created.
-- ---------------------------------------------------------------------------

create or replace function public.generate_due_recurring(p_today date)
returns setof public.transactions
language plpgsql
security invoker
set search_path = public
as $$
declare
  r public.recurring_rules;
  due date;
  made public.transactions;
  guard int;
begin
  for r in
    select * from public.recurring_rules
    where user_id = auth.uid() and not paused and auto_add and next_due <= p_today
    for update
  loop
    due := r.next_due;
    guard := 0;
    while due <= p_today and (r.end_date is null or due <= r.end_date) and guard < 400 loop
      insert into public.transactions
        (user_id, occurred_on, amount, type, category, account_id, to_account_id, payment_method, description, recurring_rule_id)
      values
        (r.user_id, due, r.amount, r.type, r.category, r.account_id, r.to_account_id, r.payment_method, r.name, r.id)
      on conflict (recurring_rule_id, occurred_on) where recurring_rule_id is not null do nothing
      returning * into made;
      if made.id is not null then
        return next made;
      end if;
      made := null;
      due := public.recurring_next_date(due, r.frequency, r.anchor_day);
      guard := guard + 1;
    end loop;
    update public.recurring_rules set next_due = due where id = r.id;
  end loop;
end;
$$;

-- Records one reminder-only rule's due payment (after you confirm it) and moves it on.
create or replace function public.confirm_recurring(p_rule uuid)
returns public.transactions
language plpgsql
security invoker
set search_path = public
as $$
declare
  r public.recurring_rules;
  made public.transactions;
begin
  select * into r from public.recurring_rules where id = p_rule and user_id = auth.uid() for update;
  if not found then
    raise exception 'rule not found';
  end if;
  insert into public.transactions
    (user_id, occurred_on, amount, type, category, account_id, to_account_id, payment_method, description, recurring_rule_id)
  values
    (r.user_id, r.next_due, r.amount, r.type, r.category, r.account_id, r.to_account_id, r.payment_method, r.name, r.id)
  on conflict (recurring_rule_id, occurred_on) where recurring_rule_id is not null do nothing
  returning * into made;
  update public.recurring_rules
    set next_due = public.recurring_next_date(r.next_due, r.frequency, r.anchor_day)
    where id = r.id;
  return made;
end;
$$;

-- Skips one due date without recording anything.
create or replace function public.skip_recurring(p_rule uuid)
returns void
language sql
security invoker
set search_path = public
as $$
  update public.recurring_rules
    set next_due = public.recurring_next_date(next_due, frequency, anchor_day)
    where id = p_rule and user_id = auth.uid();
$$;

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------

alter table public.budgets enable row level security;
alter table public.recurring_rules enable row level security;

create policy "own budgets" on public.budgets
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own recurring rules" on public.recurring_rules
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select, insert, update, delete on public.budgets, public.recurring_rules to authenticated;
grant execute on function public.generate_due_recurring(date), public.confirm_recurring(uuid),
  public.skip_recurring(uuid), public.recurring_next_date(date, text, int) to authenticated;
