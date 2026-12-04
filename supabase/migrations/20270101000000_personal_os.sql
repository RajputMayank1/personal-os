-- Personal OS layer: modules you can switch off, a task inbox with due times,
-- priorities and repeats, areas on projects, focus time logged against a
-- project or task, habits that tick themselves off from other modules, habits
-- with an amount or an "N times a week" target, and tags on money.

-- ---------------------------------------------------------------------------
-- Modules you've switched off (hidden from the menus and from Today).
-- ---------------------------------------------------------------------------
alter table public.user_settings
  add column hidden_modules text[] not null default '{}' check (cardinality(hidden_modules) <= 40),
  -- One morning notification with the day's tasks, habits, bills and dates,
  -- instead of separate habit and life reminders.
  add column morning_briefing boolean not null default false;

-- ---------------------------------------------------------------------------
-- Tasks: a time on the due date, a repeat, tags, and where an automatic task
-- came from (so it is only ever made once).
-- ---------------------------------------------------------------------------
alter table public.tasks
  add column due_time time,
  add column repeat text check (repeat in ('daily', 'weekdays', 'weekly', 'monthly')),
  add column tags text[] not null default '{}' check (cardinality(tags) <= 10),
  add column source text check (char_length(source) <= 120);
alter table public.tasks add constraint tasks_user_source unique (user_id, source);
-- The inbox: tasks with no project and no top-3 day.
create index tasks_user_inbox on public.tasks (user_id, created_at desc)
  where deleted_at is null and project_id is null and focus_date is null;

-- When a repeating task is done, the next one is made with the next due date.
create or replace function public.next_repeat_date(d date, rule text)
returns date
language sql
immutable
set search_path = ''
as $$
  select case rule
    when 'daily' then d + 1
    when 'weekdays' then d + case extract(isodow from d)::int when 5 then 3 when 6 then 2 else 1 end
    when 'weekly' then d + 7
    when 'monthly' then (d + interval '1 month')::date
  end;
$$;

create or replace function public.repeat_task()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare next_due date;
begin
  if new.repeat is null or new.status <> 'completed' or old.status = 'completed' or new.deleted_at is not null then
    return new;
  end if;
  next_due := public.next_repeat_date(coalesce(new.due_date, (new.completed_at at time zone 'UTC')::date), new.repeat);
  insert into public.tasks (user_id, title, notes, priority, due_date, due_time, repeat, tags, project_id, parent_id, sort_order, estimate_min)
  values (new.user_id, new.title, new.notes, new.priority, next_due, new.due_time, new.repeat, new.tags, new.project_id, new.parent_id, new.sort_order, new.estimate_min);
  -- Only the newest one repeats.
  new.repeat := null;
  return new;
end;
$$;

create trigger tasks_repeat before update of status on public.tasks
  for each row execute function public.repeat_task();

-- ---------------------------------------------------------------------------
-- Projects belong to an area of life (same areas as goals).
-- ---------------------------------------------------------------------------
alter table public.projects
  add column area text check (area in ('health', 'money', 'career', 'learning', 'relationships', 'personal'));

-- ---------------------------------------------------------------------------
-- Focus time against a project or a task.
-- ---------------------------------------------------------------------------
alter table public.time_entries
  add column project_id uuid,
  add column task_id uuid,
  add foreign key (project_id, user_id) references public.projects (id, user_id) on delete set null (project_id),
  add foreign key (task_id, user_id) references public.tasks (id, user_id) on delete set null (task_id);
create index time_entries_project on public.time_entries (project_id) where project_id is not null;
create index time_entries_task on public.time_entries (task_id) where task_id is not null;

-- A finished session adds its minutes to the task's time spent, and the task's
-- project is filled in when only the task was picked.
create or replace function public.time_entry_links()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare mins integer;
begin
  if new.task_id is not null and new.project_id is null then
    select t.project_id into new.project_id from public.tasks t where t.id = new.task_id;
  end if;
  if new.task_id is not null and new.ended_at is not null and (tg_op = 'INSERT' or old.ended_at is null) then
    mins := greatest(0, round(extract(epoch from (new.ended_at - new.started_at)) / 60))::int;
    update public.tasks set actual_min = coalesce(actual_min, 0) + mins,
      status = case when status = 'not_started' then 'in_progress' else status end
    where id = new.task_id;
  end if;
  return new;
end;
$$;

create trigger time_entries_links before insert or update of ended_at, task_id on public.time_entries
  for each row execute function public.time_entry_links();

-- ---------------------------------------------------------------------------
-- Habits: a link to a goal, an "N times a week" target, an amount per day,
-- and a module that ticks it off for you.
-- ---------------------------------------------------------------------------
alter table public.goals add constraint goals_id_user unique (id, user_id);
alter table public.habits
  add column goal_id uuid,
  add foreign key (goal_id, user_id) references public.goals (id, user_id) on delete set null (goal_id),
  add column per_week smallint check (per_week between 1 and 6),
  add column auto_from text check (auto_from in ('workout', 'focus', 'reading', 'steps', 'water'));

-- An amount logged towards a habit's daily goal ("1.5 of 3 L"). A day with
-- some but not all of the goal is "partial", which doesn't count as done.
alter table public.habit_logs add column value numeric check (value >= 0 and value <= 1000000);
alter table public.habit_logs drop constraint habit_logs_status_check;
alter table public.habit_logs add constraint habit_logs_status_check check (status in ('done', 'freeze', 'pause', 'skip', 'partial'));

-- A habit's daily goal in the unit a module counts in (ml, minutes, pages,
-- steps), or null when its unit doesn't fit and the module's own goal is used.
create or replace function public.habit_goal_amount(p_value numeric, p_unit text, p_from text)
returns numeric
language sql
immutable
set search_path = ''
as $$
  select case
    when p_value is null then null
    when p_from = 'water' then case
      when p_unit ~* '^(ml|millilit)' then p_value
      when p_unit ~* '^(l|ltr|lit)' then p_value * 1000
      when p_unit ~* '^(glass|cup)' then p_value * 250
      when p_unit ~* '^bottle' then p_value * 500
    end
    when p_from = 'focus' then case
      when p_unit ~* '^(m|min)' then p_value
      when p_unit ~* '^(h|hr|hour)' then p_value * 60
    end
    when p_from = 'reading' then case when p_unit ~* '^(page|pg|p$)' then p_value end
    when p_from = 'steps' then case
      when p_unit ~* '^step' then p_value
      when p_unit ~* '^k' then p_value * 1000
    end
  end;
$$;

-- Ticks off a user's habits that come from a module, for one day. Never
-- overwrites a done day, a pause or a freeze, and only touches habits that
-- had started. With an amount, the habit's goal (or p_default) must be reached.
create or replace function public.auto_check_habits(p_user uuid, p_day date, p_from text, p_amount numeric default null, p_default numeric default null)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  insert into public.habit_logs (user_id, habit_id, log_date, status, value)
  select h.user_id, h.id, p_day, 'done', p_amount
  from public.habits h
  where h.user_id = p_user and h.auto_from = p_from and not h.archived and h.start_date <= p_day
    and h.kind = 'build'
    and (p_amount is null
      or coalesce(public.habit_goal_amount(h.goal_value, h.goal_unit, p_from), p_default) is null
      or p_amount >= coalesce(public.habit_goal_amount(h.goal_value, h.goal_unit, p_from), p_default))
  on conflict (habit_id, log_date) do update set status = 'done', reason = null, value = excluded.value
    where public.habit_logs.status in ('skip', 'partial');
end;
$$;

-- A workout from the fitness plan, Quick log or a connected app.
create or replace function public.auto_habits_workout()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  perform public.auto_check_habits(new.user_id, new.done_on, 'workout');
  return new;
end;
$$;
create trigger workout_logs_auto_habits after insert on public.workout_logs
  for each row execute function public.auto_habits_workout();
create trigger synced_workouts_auto_habits after insert on public.synced_workouts
  for each row execute function public.auto_habits_workout();

-- Pages read in a day (all books).
create or replace function public.auto_habits_reading()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare total integer;
begin
  select coalesce(sum(pages), 0) into total from public.reading_logs where user_id = new.user_id and log_date = new.log_date;
  perform public.auto_check_habits(new.user_id, new.log_date, 'reading', total, 1);
  return new;
end;
$$;
create trigger reading_logs_auto_habits after insert or update on public.reading_logs
  for each row execute function public.auto_habits_reading();

-- Focus minutes on the session's local day.
create or replace function public.auto_habits_focus()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare tz text; d date; total numeric;
begin
  if new.ended_at is null or (tg_op = 'UPDATE' and old.ended_at is not null) then
    return new;
  end if;
  select coalesce(p.timezone, 'UTC') into tz from public.profiles p where p.user_id = new.user_id;
  d := (new.started_at at time zone coalesce(tz, 'UTC'))::date;
  select coalesce(sum(extract(epoch from (e.ended_at - e.started_at)) / 60), 0) into total
  from public.time_entries e
  where e.user_id = new.user_id and e.ended_at is not null
    and (e.started_at at time zone coalesce(tz, 'UTC'))::date = d;
  perform public.auto_check_habits(new.user_id, d, 'focus', total, 1);
  return new;
end;
$$;
create trigger time_entries_auto_habits after insert or update of ended_at on public.time_entries
  for each row execute function public.auto_habits_focus();

-- Steps and water reaching the habit's goal (or the day's health goal when
-- the habit's unit doesn't say).
create or replace function public.auto_habits_daily()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare steps_goal integer; water_goal integer;
begin
  select s.steps_goal, s.water_goal_ml into steps_goal, water_goal from public.user_settings s where s.user_id = new.user_id;
  if new.steps is not null and (tg_op = 'INSERT' or new.steps is distinct from old.steps) then
    perform public.auto_check_habits(new.user_id, new.entry_date, 'steps', new.steps, coalesce(steps_goal, 8000));
  end if;
  if new.water_ml is not null and (tg_op = 'INSERT' or new.water_ml is distinct from old.water_ml) then
    perform public.auto_check_habits(new.user_id, new.entry_date, 'water', new.water_ml, coalesce(water_goal, 2500));
  end if;
  return new;
end;
$$;
create trigger daily_entries_auto_habits after insert or update of steps, water_ml on public.daily_entries
  for each row execute function public.auto_habits_daily();

-- ---------------------------------------------------------------------------
-- Bills and subscriptions: the app adds a "Pay ..." task a few days before
-- each one is due (source 'bill:<rule>:<date>'). Once that date is paid,
-- skipped or added automatically, the rule moves on and its task is ticked off.
-- ---------------------------------------------------------------------------
create or replace function public.close_bill_tasks()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.next_due > old.next_due then
    update public.tasks set status = 'completed', completed_at = now()
    where user_id = new.user_id and status not in ('completed', 'cancelled') and deleted_at is null
      and source like 'bill:' || new.id::text || ':%'
      and substr(source, length('bill:' || new.id::text || ':') + 1) < new.next_due::text;
  end if;
  return new;
end;
$$;
create trigger recurring_rules_close_bill_tasks after update of next_due on public.recurring_rules
  for each row execute function public.close_bill_tasks();

-- ---------------------------------------------------------------------------
-- Money: free-form tags ("#trip", "#office") alongside the category.
-- ---------------------------------------------------------------------------
alter table public.transactions
  add column tags text[] not null default '{}' check (cardinality(tags) <= 10);
