-- Experiments: try one change for a set number of days (for example "no
-- caffeine after noon for 14 days"), tick off each day you kept to it, and
-- compare chosen metrics with the days before it started.

create table public.experiments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 80),
  change text check (char_length(change) <= 200),
  metrics text[] not null check (
    cardinality(metrics) between 1 and 4
    and metrics <@ array['mood', 'energy', 'stress', 'sleep', 'sleep_quality', 'steps', 'spend']
  ),
  start_date date not null,
  days smallint not null check (days between 7 and 60),
  -- How many days before the start to compare against.
  baseline_days smallint not null default 14 check (baseline_days between 7 and 60),
  -- Set when you end it early; the last day that counts.
  stopped_on date check (stopped_on is null or stopped_on >= start_date - 1),
  created_at timestamptz not null default now(),
  unique (id, user_id)
);

create index experiments_user on public.experiments (user_id, start_date desc);

create table public.experiment_logs (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  experiment_id uuid not null,
  log_date date not null,
  kept boolean not null,
  created_at timestamptz not null default now(),
  primary key (experiment_id, log_date),
  foreign key (experiment_id, user_id) references public.experiments (id, user_id) on delete cascade
);

create index experiment_logs_user on public.experiment_logs (user_id, log_date);

-- Logs only for days inside the experiment, and not for days that haven't
-- happened yet (a day of slack for time zones ahead of the server).
create or replace function public.check_experiment_log()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  e public.experiments%rowtype;
begin
  select * into e from public.experiments where id = new.experiment_id;
  if new.log_date < e.start_date
    or new.log_date > e.start_date + e.days - 1
    or (e.stopped_on is not null and new.log_date > e.stopped_on)
    or new.log_date > current_date + 1 then
    raise exception 'That day is outside the experiment';
  end if;
  return new;
end;
$$;

create trigger experiment_logs_check before insert or update on public.experiment_logs
  for each row execute function public.check_experiment_log();

-- A backstop on running experiments. The app allows 3, counted in your own
-- time zone; this looser limit only stops runaway inserts.
create or replace function public.check_experiment_limit()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (
    select count(*) from public.experiments
    where user_id = new.user_id and id <> new.id and stopped_on is null
      and start_date + days - 1 >= current_date - 1
  ) >= 5 then
    raise exception 'Too many experiments running at once';
  end if;
  return new;
end;
$$;

create trigger experiments_limit before insert on public.experiments
  for each row execute function public.check_experiment_limit();

alter table public.experiments enable row level security;
alter table public.experiment_logs enable row level security;
create policy "own experiments" on public.experiments
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own experiment logs" on public.experiment_logs
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.experiments, public.experiment_logs to authenticated;
