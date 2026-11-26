-- Travel (trips with a budget, packing list and places; expenses are ordinary
-- transactions tagged with the trip) and stuff (things you own: collections,
-- value, condition and cost per use).

create table public.trips (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  destination text check (char_length(destination) <= 80),
  start_date date not null,
  end_date date not null,
  budget numeric(14, 2) check (budget > 0 and budget < 1e12),
  notes text check (char_length(notes) <= 2000),
  created_at timestamptz not null default now(),
  check (end_date >= start_date and end_date - start_date <= 366),
  unique (id, user_id)
);
create index trips_user on public.trips (user_id, start_date);

create table public.packing_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  trip_id uuid not null,
  name text not null check (char_length(name) between 1 and 80),
  packed boolean not null default false,
  created_at timestamptz not null default now(),
  foreign key (trip_id, user_id) references public.trips (id, user_id) on delete cascade
);
create index packing_items_trip on public.packing_items (trip_id);

create table public.places (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  location text check (char_length(location) <= 80),
  trip_id uuid,
  visited boolean not null default false,
  visited_on date,
  note text check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  foreign key (trip_id, user_id) references public.trips (id, user_id) on delete set null (trip_id)
);
create index places_user on public.places (user_id);

-- Trip expenses are normal transactions, so they count in Money too.
alter table public.transactions add column trip_id uuid;
alter table public.transactions
  add constraint transactions_trip_fk foreign key (trip_id, user_id) references public.trips (id, user_id) on delete set null (trip_id);
create index transactions_trip on public.transactions (trip_id) where trip_id is not null;

create table public.possessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  -- A collection to group by: "Sneakers", "Electronics", "Watches".
  collection text check (char_length(collection) <= 40),
  purchase_price numeric(14, 2) check (purchase_price >= 0 and purchase_price < 1e12),
  purchased_on date,
  current_value numeric(14, 2) check (current_value >= 0 and current_value < 1e12),
  condition text check (condition in ('new', 'like_new', 'good', 'fair', 'poor')),
  -- Times used, for cost per use.
  uses integer not null default 0 check (uses between 0 and 1000000),
  notes text check (char_length(notes) <= 500),
  -- Sold, given away or thrown out.
  gone boolean not null default false,
  created_at timestamptz not null default now()
);
create index possessions_user on public.possessions (user_id) where not gone;

alter table public.trips enable row level security;
alter table public.packing_items enable row level security;
alter table public.places enable row level security;
alter table public.possessions enable row level security;
create policy "own trips" on public.trips for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own packing" on public.packing_items for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own places" on public.places for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own possessions" on public.possessions for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.trips, public.packing_items, public.places, public.possessions to authenticated;
