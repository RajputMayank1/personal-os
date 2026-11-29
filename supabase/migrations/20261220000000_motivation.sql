-- Motivation notifications: one or two a day, picked from a batch of 9 written
-- once a week, and a "smart" morning message that reacts to yesterday's logs
-- (a thank-you after a workout or a goal, a gentle nudge after a slow day).

alter table public.user_settings
  -- Morning motivation. Null: off.
  add column motivation_time time default '08:00',
  -- Optional second one later in the day. Null: off.
  add column motivation2_time time,
  -- Let the morning message react to what you logged yesterday.
  add column smart_notifications boolean not null default true;

-- One batch of messages per week (Monday), shared by everyone. Written by the
-- server's reminder job (service role) from built-in messages or the optional
-- AI, which is never sent anything about anyone. No policies: users never
-- read it directly.
create table public.motivation_batches (
  week_start date primary key,
  messages jsonb not null check (jsonb_typeof(messages) = 'array' and jsonb_array_length(messages) between 1 and 20),
  source text not null check (source in ('ai', 'library')),
  created_at timestamptz not null default now()
);

alter table public.motivation_batches enable row level security;
