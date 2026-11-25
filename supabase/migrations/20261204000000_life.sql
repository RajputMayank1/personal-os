-- Life admin (documents, insurance, warranties, vehicle service: anything with
-- a date to renew or replace) and people (birthdays, keeping in touch, gift ideas).

create table public.life_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null default 'other' check (kind in ('document', 'insurance', 'warranty', 'vehicle', 'home', 'other')),
  title text not null check (char_length(title) between 1 and 80),
  -- Expiry, renewal or service date.
  due_date date not null,
  -- Renews every N months (insurance 12, car service 6). Null: happens once.
  repeat_months smallint check (repeat_months between 1 and 120),
  remind_days smallint not null default 30 check (remind_days between 0 and 365),
  note text check (char_length(note) <= 500),
  archived boolean not null default false,
  created_at timestamptz not null default now()
);

create index life_items_user_due on public.life_items (user_id, due_date) where not archived;

create table public.people (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  relation text check (char_length(relation) <= 30),
  birthday_month smallint check (birthday_month between 1 and 12),
  birthday_day smallint check (birthday_day between 1 and 31),
  birth_year smallint check (birth_year between 1900 and 2100),
  -- Remind me to get in touch every N days. Null: no reminder.
  contact_every_days smallint check (contact_every_days between 1 and 365),
  last_contacted date,
  gift_ideas text check (char_length(gift_ideas) <= 1000),
  note text check (char_length(note) <= 500),
  archived boolean not null default false,
  created_at timestamptz not null default now(),
  check ((birthday_month is null) = (birthday_day is null)),
  check (birth_year is null or birthday_month is not null)
);

create index people_user on public.people (user_id) where not archived;

alter table public.life_items enable row level security;
alter table public.people enable row level security;
create policy "own life items" on public.life_items
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own people" on public.people
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.life_items, public.people to authenticated;

-- A morning reminder time for these (null: off).
alter table public.user_settings
  add column life_reminder_time time default '09:00';
