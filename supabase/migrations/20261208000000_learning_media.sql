-- Learning (books with pages read, courses, skills with levels and practice)
-- and media (movies, shows, games, podcasts: a watchlist with ratings).

create table public.books (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 150),
  author text check (char_length(author) <= 100),
  total_pages integer check (total_pages between 1 and 20000),
  current_page integer not null default 0 check (current_page >= 0),
  status text not null default 'reading' check (status in ('want', 'reading', 'finished', 'dropped')),
  rating smallint check (rating between 1 and 5),
  started_on date,
  finished_on date,
  notes text check (char_length(notes) <= 2000),
  created_at timestamptz not null default now(),
  check (total_pages is null or current_page <= total_pages)
);
create index books_user on public.books (user_id, status);

-- Pages read on a day, so you can see reading over time.
create table public.reading_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  book_id uuid not null references public.books (id) on delete cascade,
  log_date date not null,
  pages integer not null check (pages between 1 and 5000),
  created_at timestamptz not null default now()
);
create index reading_logs_user_day on public.reading_logs (user_id, log_date);

create table public.courses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 150),
  provider text check (char_length(provider) <= 60),
  total_lessons smallint check (total_lessons between 1 and 2000),
  done_lessons smallint not null default 0 check (done_lessons >= 0),
  status text not null default 'active' check (status in ('active', 'finished', 'dropped')),
  target_date date,
  finished_on date,
  created_at timestamptz not null default now(),
  check (total_lessons is null or done_lessons <= total_lessons)
);
create index courses_user on public.courses (user_id, status);

create table public.skills (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  -- 1 = just starting, 10 = expert.
  level smallint not null default 1 check (level between 1 and 10),
  target_level smallint check (target_level between 1 and 10),
  note text check (char_length(note) <= 300),
  archived boolean not null default false,
  created_at timestamptz not null default now()
);
create index skills_user on public.skills (user_id) where not archived;

create table public.skill_practice (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  skill_id uuid not null references public.skills (id) on delete cascade,
  practiced_on date not null,
  minutes smallint not null check (minutes between 1 and 1440),
  note text check (char_length(note) <= 200),
  created_at timestamptz not null default now()
);
create index skill_practice_user_day on public.skill_practice (user_id, practiced_on);

create table public.media_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null check (kind in ('movie', 'show', 'game', 'podcast', 'anime', 'other')),
  title text not null check (char_length(title) between 1 and 150),
  status text not null default 'want' check (status in ('want', 'in_progress', 'done', 'dropped')),
  rating smallint check (rating between 1 and 5),
  -- Where you are, e.g. "S2 E5" or "Chapter 3".
  progress text check (char_length(progress) <= 30),
  platform text check (char_length(platform) <= 40),
  finished_on date,
  notes text check (char_length(notes) <= 1000),
  created_at timestamptz not null default now()
);
create index media_items_user on public.media_items (user_id, status);

alter table public.books enable row level security;
alter table public.reading_logs enable row level security;
alter table public.courses enable row level security;
alter table public.skills enable row level security;
alter table public.skill_practice enable row level security;
alter table public.media_items enable row level security;
create policy "own books" on public.books for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own reading logs" on public.reading_logs for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and exists (select 1 from public.books b where b.id = book_id and b.user_id = auth.uid()));
create policy "own courses" on public.courses for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own skills" on public.skills for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own skill practice" on public.skill_practice for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and exists (select 1 from public.skills s where s.id = skill_id and s.user_id = auth.uid()));
create policy "own media" on public.media_items for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.books, public.reading_logs, public.courses, public.skills, public.skill_practice, public.media_items to authenticated;
