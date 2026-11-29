-- Connected apps (Strava, and Fitbit through the Google Health API).
-- Tokens are written and read only by the server (service role). Users can see
-- that a connection exists and when it last synced, but never the tokens.

create table public.app_connections (
  user_id uuid not null references auth.users (id) on delete cascade,
  provider text not null check (provider in ('strava', 'fitbit')),
  external_id text,
  access_token text not null,
  refresh_token text,
  expires_at timestamptz,
  scope text,
  connected_at timestamptz not null default now(),
  last_sync_at timestamptz,
  -- Plain-language reason the last sync failed, cleared on success.
  last_error text check (char_length(last_error) <= 300),
  primary key (user_id, provider)
);

alter table public.app_connections enable row level security;
create policy "read own connections" on public.app_connections
  for select using (user_id = auth.uid());
-- Supabase grants every role all privileges on new tables by default, so take
-- them back and allow only the columns that are safe to show. The token
-- columns stay out of reach of signed-in users.
revoke all on public.app_connections from anon, authenticated;
grant select (user_id, provider, connected_at, last_sync_at, last_error) on public.app_connections to authenticated;

-- Workouts brought in from a connected app. Read-only to users; the server
-- writes them and keeps them in step with the app (one row per activity).
create table public.synced_workouts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  provider text not null check (provider in ('strava', 'fitbit')),
  external_id text not null check (char_length(external_id) <= 200),
  done_on date not null,
  started_at timestamptz,
  kind text not null check (char_length(kind) <= 60),
  name text check (char_length(name) <= 200),
  duration_min integer check (duration_min between 0 and 2880),
  distance_m integer check (distance_m between 0 and 2000000),
  calories integer check (calories between 0 and 20000),
  created_at timestamptz not null default now(),
  unique (user_id, provider, external_id)
);

create index synced_workouts_user_date on public.synced_workouts (user_id, done_on desc);

alter table public.synced_workouts enable row level security;
create policy "read own synced workouts" on public.synced_workouts
  for select using (user_id = auth.uid());
revoke all on public.synced_workouts from anon, authenticated;
grant select on public.synced_workouts to authenticated;
