-- Heart readings from a connected app: heart rate variability and resting
-- heart rate, one row a day. Read-only to users; the server writes them. They
-- sit apart from daily_entries because nobody types them in.
create table public.synced_vitals (
  user_id uuid not null references auth.users (id) on delete cascade,
  provider text not null check (provider in ('strava', 'fitbit')),
  reading_on date not null,
  -- Overnight average RMSSD, in milliseconds.
  hrv_ms numeric(5, 1) check (hrv_ms between 1 and 300),
  resting_bpm smallint check (resting_bpm between 25 and 200),
  primary key (user_id, provider, reading_on)
);

alter table public.synced_vitals enable row level security;
create policy "read own synced vitals" on public.synced_vitals
  for select using (user_id = auth.uid());
revoke all on public.synced_vitals from anon, authenticated;
grant select on public.synced_vitals to authenticated;
