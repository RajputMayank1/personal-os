-- Reminder notifications (web push): the devices you turned them on for, a
-- time for the habits reminder, and a record of what was sent so nothing is
-- sent twice in a day.

create table public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  endpoint text not null unique check (char_length(endpoint) between 10 and 1000 and endpoint like 'https://%'),
  p256dh text not null check (char_length(p256dh) between 20 and 200),
  auth text not null check (char_length(auth) between 10 and 100),
  device text check (char_length(device) <= 120),
  created_at timestamptz not null default now()
);

create index push_subscriptions_user on public.push_subscriptions (user_id);

alter table public.push_subscriptions enable row level security;
create policy "own push subscriptions" on public.push_subscriptions
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.push_subscriptions to authenticated;

-- Null means no habits reminder. The check-in reminder uses checkin_reminder_time.
alter table public.user_settings
  add column habit_reminder_time time;

-- Written only by the server's reminder job (service role). `ref` tells apart
-- several reminders of one kind on the same day, such as two birthdays.
create table public.reminder_sends (
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (char_length(kind) <= 30),
  ref text not null default '' check (char_length(ref) <= 100),
  day date not null,
  sent_at timestamptz not null default now(),
  primary key (user_id, kind, ref, day)
);

alter table public.reminder_sends enable row level security;
