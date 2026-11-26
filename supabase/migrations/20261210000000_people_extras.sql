-- People: a log of conversations and time together, and favors (who owes whom).

create table public.interactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  person_id uuid not null references public.people (id) on delete cascade,
  happened_on date not null,
  kind text not null default 'talk' check (kind in ('call', 'meet', 'message', 'talk')),
  note text check (char_length(note) <= 1000),
  created_at timestamptz not null default now()
);
create index interactions_person on public.interactions (person_id, happened_on desc);
create index interactions_user_day on public.interactions (user_id, happened_on);

create table public.favors (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  person_id uuid not null references public.people (id) on delete cascade,
  -- 'i_owe': they did something for me (or lent me money). 'they_owe': the other way.
  direction text not null check (direction in ('i_owe', 'they_owe')),
  what text not null check (char_length(what) between 1 and 200),
  amount numeric(14, 2) check (amount > 0 and amount < 1e12),
  happened_on date not null,
  settled_on date,
  created_at timestamptz not null default now()
);
create index favors_user on public.favors (user_id) where settled_on is null;

alter table public.interactions enable row level security;
alter table public.favors enable row level security;
create policy "own interactions" on public.interactions for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and exists (select 1 from public.people p where p.id = person_id and p.user_id = auth.uid()));
create policy "own favors" on public.favors for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and exists (select 1 from public.people p where p.id = person_id and p.user_id = auth.uid()));
grant select, insert, update, delete on public.interactions, public.favors to authenticated;
