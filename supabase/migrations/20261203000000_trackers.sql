-- Custom trackers: anything you want to log daily, built from up to 6 fields
-- (number, checkbox, 1-5 scale, text, or a timer in minutes). One entry per
-- tracker per day.

create table public.trackers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  emoji text check (char_length(emoji) <= 8),
  -- [{ "id": "f1", "label": "Cups", "type": "number", "unit": "cups" }, ...]; checked in the app too.
  fields jsonb not null check (jsonb_typeof(fields) = 'array' and jsonb_array_length(fields) between 1 and 6 and pg_column_size(fields) < 4000),
  archived boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

create index trackers_user on public.trackers (user_id) where not archived;

create table public.tracker_entries (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  tracker_id uuid not null,
  entry_date date not null,
  -- { "f1": 2, "f2": true, "f3": "note" }
  data jsonb not null check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 4000),
  updated_at timestamptz not null default now(),
  primary key (tracker_id, entry_date),
  foreign key (tracker_id, user_id) references public.trackers (id, user_id) on delete cascade
);

create index tracker_entries_user_date on public.tracker_entries (user_id, entry_date);

alter table public.trackers enable row level security;
alter table public.tracker_entries enable row level security;
create policy "own trackers" on public.trackers
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own tracker entries" on public.tracker_entries
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.trackers, public.tracker_entries to authenticated;
