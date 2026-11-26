-- Study: exam prep (subjects and chapters from a template or your own) and
-- extreme study sessions that lock the rest of the app until the time is up.

create table public.exams (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  -- Which built-in template it started from (jee, neet, upsc, ...), or null for your own.
  template text check (char_length(template) <= 30),
  exam_date date,
  archived boolean not null default false,
  created_at timestamptz not null default now()
);
create index exams_user on public.exams (user_id) where not archived;

create table public.exam_subjects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  exam_id uuid not null references public.exams (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  sort_order smallint not null default 0,
  created_at timestamptz not null default now()
);
create index exam_subjects_exam on public.exam_subjects (exam_id, sort_order);

create table public.exam_chapters (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  exam_id uuid not null references public.exams (id) on delete cascade,
  subject_id uuid not null references public.exam_subjects (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  sort_order smallint not null default 0,
  -- 0 not started, 1 studied, 2 practised (questions done), 3 revised.
  stage smallint not null default 0 check (stage between 0 and 3),
  revisions smallint not null default 0 check (revisions between 0 and 99),
  weak boolean not null default false,
  updated_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create index exam_chapters_subject on public.exam_chapters (subject_id, sort_order);
create index exam_chapters_exam on public.exam_chapters (exam_id);

create table public.study_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  started_at timestamptz not null default now(),
  -- The whole session, breaks included.
  planned_min smallint not null check (planned_min between 5 and 600),
  -- Pomodoro rhythm inside the session; both null means no breaks.
  work_min smallint check (work_min between 10 and 180),
  break_min smallint check (break_min between 1 and 60),
  intent text check (char_length(intent) <= 140),
  exam_id uuid references public.exams (id) on delete set null,
  subject_id uuid references public.exam_subjects (id) on delete set null,
  chapter_id uuid references public.exam_chapters (id) on delete set null,
  ended_at timestamptz,
  status text not null default 'running' check (status in ('running', 'done', 'early')),
  focus_min smallint check (focus_min between 0 and 600),
  -- Times you switched away from the app, and for how long in total.
  leaves smallint not null default 0 check (leaves between 0 and 999),
  away_sec integer not null default 0 check (away_sec between 0 and 86400),
  -- Times you tapped "I got distracted".
  distractions smallint not null default 0 check (distractions between 0 and 999),
  -- Thoughts parked during the session, one per line.
  parked text check (char_length(parked) <= 2000),
  rating smallint check (rating between 1 and 5),
  goal_met boolean,
  created_at timestamptz not null default now(),
  check ((work_min is null) = (break_min is null)),
  check (ended_at is null or ended_at >= started_at),
  check ((status = 'running') = (ended_at is null))
);
-- Only one study session at a time.
create unique index study_sessions_one_running on public.study_sessions (user_id) where ended_at is null;
create index study_sessions_user_start on public.study_sessions (user_id, started_at desc);

alter table public.exams enable row level security;
alter table public.exam_subjects enable row level security;
alter table public.exam_chapters enable row level security;
alter table public.study_sessions enable row level security;

create policy "own exams" on public.exams for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own exam subjects" on public.exam_subjects for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and exists (select 1 from public.exams e where e.id = exam_id and e.user_id = auth.uid()));
-- A chapter's subject must be one of yours and belong to the same exam.
create policy "own exam chapters" on public.exam_chapters for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and exists (select 1 from public.exam_subjects s where s.id = subject_id and s.exam_id = exam_chapters.exam_id and s.user_id = auth.uid()));
create policy "own study sessions" on public.study_sessions for all using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and (exam_id is null or exists (select 1 from public.exams e where e.id = exam_id and e.user_id = auth.uid()))
    and (subject_id is null or exists (select 1 from public.exam_subjects s where s.id = subject_id and s.user_id = auth.uid()))
    and (chapter_id is null or exists (select 1 from public.exam_chapters c where c.id = chapter_id and c.user_id = auth.uid()))
  );
grant select, insert, update, delete on public.exams, public.exam_subjects, public.exam_chapters, public.study_sessions to authenticated;

-- Creates an exam with its subjects and chapters in one go (from a template or
-- your own list): {"subjects": [{"name": "Physics", "chapters": ["Kinematics", ...]}, ...]}.
create function public.create_exam(p_name text, p_template text, p_date date, p_subjects jsonb)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  ex uuid;
  sub uuid;
  s jsonb;
  c text;
  si int := 0;
  ci int;
  total int := 0;
begin
  if jsonb_typeof(p_subjects) <> 'array' or jsonb_array_length(p_subjects) = 0 then
    raise exception 'Add at least one subject' using errcode = '22023';
  end if;
  if jsonb_array_length(p_subjects) > 30 then
    raise exception 'Up to 30 subjects' using errcode = '22023';
  end if;
  insert into exams (name, template, exam_date) values (p_name, p_template, p_date) returning id into ex;
  for s in select * from jsonb_array_elements(p_subjects) loop
    insert into exam_subjects (exam_id, name, sort_order) values (ex, s ->> 'name', si) returning id into sub;
    si := si + 1;
    ci := 0;
    for c in select jsonb_array_elements_text(coalesce(s -> 'chapters', '[]'::jsonb)) loop
      insert into exam_chapters (exam_id, subject_id, name, sort_order) values (ex, sub, c, ci);
      ci := ci + 1;
      total := total + 1;
    end loop;
  end loop;
  if total > 600 then
    raise exception 'Up to 600 chapters' using errcode = '22023';
  end if;
  return ex;
end $$;
revoke execute on function public.create_exam(text, text, date, jsonb) from public, anon;
grant execute on function public.create_exam(text, text, date, jsonb) to authenticated;
