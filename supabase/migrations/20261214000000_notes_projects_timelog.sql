-- Quick notes (Keep-style: colours, pins, labels, checklists), projects with
-- sub-projects and nested tasks, and daily goals for the time log.

-- ---------------------------------------------------------------------------
-- projects: a project can sit inside another project (sub-projects)
-- ---------------------------------------------------------------------------
create table public.projects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  parent_id uuid,
  name text not null check (char_length(name) between 1 and 80),
  description text check (char_length(description) <= 2000),
  emoji text check (char_length(emoji) <= 8),
  color text not null default 'blue' check (color in ('gray', 'red', 'orange', 'yellow', 'green', 'teal', 'blue', 'purple', 'pink')),
  status text not null default 'active' check (status in ('planning', 'active', 'paused', 'done', 'archived')),
  start_date date,
  due_date date,
  goal_id uuid references public.goals (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (parent_id is null or parent_id <> id),
  check (due_date is null or start_date is null or due_date >= start_date),
  unique (id, user_id)
);
alter table public.projects
  add constraint projects_parent_fk foreign key (parent_id, user_id) references public.projects (id, user_id) on delete cascade;
create index projects_user on public.projects (user_id, status);
create index projects_parent on public.projects (parent_id) where parent_id is not null;
create trigger projects_updated_at before update on public.projects
  for each row execute function public.set_updated_at();

-- Project tasks are ordinary tasks, so one can also be a top 3 for today.
-- A task inside another task is a subtask (any depth).
alter table public.tasks add constraint tasks_id_user unique (id, user_id);
alter table public.tasks add column project_id uuid;
alter table public.tasks add column parent_id uuid;
alter table public.tasks add column sort_order integer not null default 0;
alter table public.tasks
  add constraint tasks_project_fk foreign key (project_id, user_id) references public.projects (id, user_id) on delete cascade;
alter table public.tasks
  add constraint tasks_parent_fk foreign key (parent_id, user_id) references public.tasks (id, user_id) on delete cascade;
alter table public.tasks add constraint tasks_parent_not_self check (parent_id is null or parent_id <> id);
create index tasks_project on public.tasks (project_id, sort_order) where project_id is not null;
create index tasks_parent on public.tasks (parent_id) where parent_id is not null;

-- ---------------------------------------------------------------------------
-- notes
-- ---------------------------------------------------------------------------
create table public.notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text check (char_length(title) <= 120),
  body text check (char_length(body) <= 20000),
  -- A checklist note: [{"text": "Milk", "done": false}, ...]
  items jsonb check (items is null or (jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 200)),
  color text not null default 'default' check (color in ('default', 'red', 'orange', 'yellow', 'green', 'teal', 'blue', 'purple', 'pink', 'gray')),
  pinned boolean not null default false,
  archived boolean not null default false,
  labels text[] not null default '{}' check (cardinality(labels) <= 10),
  project_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (project_id, user_id) references public.projects (id, user_id) on delete set null (project_id)
);
create index notes_user on public.notes (user_id, archived, pinned, updated_at desc);
create index notes_project on public.notes (project_id) where project_id is not null;
create trigger notes_updated_at before update on public.notes
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- time log: a daily goal per activity (time itself lives in time_entries)
-- ---------------------------------------------------------------------------
create table public.time_goals (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  label text not null check (char_length(label) between 1 and 60),
  daily_min smallint not null check (daily_min between 1 and 960),
  created_at timestamptz not null default now(),
  primary key (user_id, label)
);

alter table public.projects enable row level security;
alter table public.notes enable row level security;
alter table public.time_goals enable row level security;
create policy "own projects" on public.projects for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and (goal_id is null or exists (select 1 from public.goals g where g.id = goal_id and g.user_id = auth.uid())));
create policy "own notes" on public.notes for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own time goals" on public.time_goals for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.projects, public.notes, public.time_goals to authenticated;
