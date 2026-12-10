-- Personal OS layer: repeating tasks, focus time on tasks, habits that tick
-- themselves off from workouts, focus, reading, steps and water.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('12121212-1212-1212-1212-121212121212', 'os@example.com'),
  ('13131313-1313-1313-1313-131313131313', 'os2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '12121212-1212-1212-1212-121212121212', false);
do $$
declare
  p uuid; t uuid; t2 uuid; n int; h_w uuid; h_f uuid; h_r uuid; h_s uuid; h_water uuid; h_other uuid; g uuid; fg uuid; b uuid;
  -- Yesterday in the user's own time zone, with focus sessions at 10:00 that
  -- day, so the checks don't depend on when the suite runs (time entries are
  -- counted by local date, which runs ahead of UTC in the evening).
  tz text := coalesce((select timezone from public.profiles where user_id = auth.uid()), 'UTC');
  d date := (now() at time zone tz)::date - 1;
  base timestamptz := (d + time '10:00') at time zone tz;
begin
  -- Settings: modules you've switched off
  update public.user_settings set hidden_modules = array['money', 'food'] where user_id = auth.uid();

  -- Tasks: due time, tags, a repeat that makes the next one when done
  insert into public.tasks (title, due_date, due_time, repeat, tags, priority) values ('Water plants', '2027-01-08', '09:00', 'weekdays', array['home'], 1) returning id into t;
  update public.tasks set status = 'completed', completed_at = now() where id = t;
  select count(*) into n from public.tasks where title = 'Water plants';
  assert n = 2, 'repeat made the next task';
  assert (select due_date from public.tasks where title = 'Water plants' and status = 'not_started') = '2027-01-11', 'Friday to Monday for weekdays';
  assert (select repeat from public.tasks where id = t) is null, 'only the newest one repeats';
  assert (select repeat from public.tasks where title = 'Water plants' and status = 'not_started') = 'weekdays', 'new one repeats';
  assert public.next_repeat_date('2027-01-31', 'monthly') = '2027-02-28', 'monthly at month end';
  begin
    insert into public.tasks (title, repeat) values ('x', 'hourly');
    assert false, 'bad repeat accepted';
  exception when check_violation then null;
  end;
  -- Automatic tasks are made once per source
  insert into public.tasks (title, due_date, source) values ('Pay Netflix', d, 'bill:x:2027-01-01');
  begin
    insert into public.tasks (title, due_date, source) values ('Pay Netflix', d, 'bill:x:2027-01-01');
    assert false, 'same source twice accepted';
  exception when unique_violation then null;
  end;

  -- Projects have an area; focus time on a task adds to its time and fills in the project
  insert into public.projects (name, area) values ('Website', 'career') returning id into p;
  insert into public.tasks (title, project_id) values ('Write copy', p) returning id into t2;
  insert into public.time_entries (label, started_at, task_id) values ('Copy', base, t2) returning id into b;
  assert (select project_id from public.time_entries where id = b) = p, 'project filled from the task';
  update public.time_entries set ended_at = base + interval '45 minutes' where id = b;
  assert (select actual_min from public.tasks where id = t2) = 45, 'minutes added to the task';
  assert (select status from public.tasks where id = t2) = 'in_progress', 'task started';
  update public.time_entries set note = 'edited' where id = b;
  assert (select actual_min from public.tasks where id = t2) = 45, 'not added twice';

  -- Habits that tick themselves off
  insert into public.goals (title) values ('Get fit') returning id into g;
  insert into public.habits (name, days, start_date, auto_from, goal_id) values ('Work out', 127, d - 10, 'workout', g) returning id into h_w;
  insert into public.habits (name, days, start_date, auto_from, goal_value, goal_unit) values ('Deep work', 127, d - 10, 'focus', 1, 'h') returning id into h_f;
  insert into public.habits (name, days, start_date, auto_from, goal_value, goal_unit) values ('Read', 127, d - 10, 'reading', 10, 'pages') returning id into h_r;
  insert into public.habits (name, days, start_date, auto_from) values ('Walk', 127, d - 10, 'steps') returning id into h_s;
  insert into public.habits (name, days, start_date, auto_from, goal_value, goal_unit) values ('Water', 127, d - 10, 'water', 8, 'glasses') returning id into h_water;
  insert into public.habits (name, days, start_date, per_week) values ('Swim', 127, d - 10, 3) returning id into h_other;
  begin
    insert into public.habits (name, auto_from) values ('x', 'magic');
    assert false, 'bad auto_from accepted';
  exception when check_violation then null;
  end;

  insert into public.fitness_goals (goal_text, category, level, days_per_week, minutes, start_date, end_date) values ('Fit', 'stamina', 'beginner', 3, 20, d - 30, d + 30) returning id into fg;
  insert into public.workout_logs (goal_id, done_on) values (fg, d);
  assert (select status from public.habit_logs where habit_id = h_w and log_date = d) = 'done', 'workout ticks the habit';

  -- Focus: 45 minutes is below 1 h, the task's session above pushes it over
  assert not exists (select 1 from public.habit_logs where habit_id = h_f and log_date = d), 'focus under goal';
  insert into public.time_entries (label, started_at, ended_at) values ('More', base + interval '1 hour', base + interval '90 minutes');
  assert (select status from public.habit_logs where habit_id = h_f and log_date = d) = 'done', 'focus over goal ticks';

  insert into public.books (title, status) values ('Book', 'reading') returning id into b;
  insert into public.reading_logs (book_id, log_date, pages) values (b, d, 4);
  assert not exists (select 1 from public.habit_logs where habit_id = h_r and log_date = d), 'reading under goal';
  insert into public.reading_logs (book_id, log_date, pages) values (b, d, 7);
  assert (select status from public.habit_logs where habit_id = h_r and log_date = d) = 'done', 'reading over goal';

  insert into public.daily_entries (entry_date, steps) values (d, 3000);
  assert not exists (select 1 from public.habit_logs where habit_id = h_s and log_date = d), 'steps under default goal';
  update public.daily_entries set steps = 9000 where entry_date = d;
  assert (select status from public.habit_logs where habit_id = h_s and log_date = d) = 'done', 'steps over default goal';

  perform public.add_water(d, 1500);
  assert not exists (select 1 from public.habit_logs where habit_id = h_water and log_date = d), 'water under 8 glasses';
  perform public.add_water(d, 500);
  assert (select status from public.habit_logs where habit_id = h_water and log_date = d) = 'done', '2 L = 8 glasses';

  -- Never overwrites a pause; does replace a partial
  insert into public.habit_logs (habit_id, log_date, status, value) values (h_w, d - 1, 'partial', 10);
  insert into public.workout_logs (goal_id, done_on) values (fg, d - 1);
  assert (select status from public.habit_logs where habit_id = h_w and log_date = d - 1) = 'done', 'partial becomes done';
  insert into public.habit_logs (habit_id, log_date, status, reason) values (h_w, d - 2, 'pause', 'sick');
  insert into public.workout_logs (goal_id, done_on) values (fg, d - 2);
  assert (select status from public.habit_logs where habit_id = h_w and log_date = d - 2) = 'pause', 'pause kept';
  -- Not before the habit started
  insert into public.workout_logs (goal_id, done_on) values (fg, d - 20);
  assert not exists (select 1 from public.habit_logs where habit_id = h_w and log_date = d - 20), 'not before start';

  -- Money tags
  insert into public.accounts (name, type) values ('Cash', 'cash') returning id into b;
  insert into public.transactions (type, amount, occurred_on, account_id, category, tags) values ('expense', 450, d, b, 'Food', array['coffee']);

  -- A bill's task is ticked off once the bill moves on
  insert into public.recurring_rules (name, type, amount, category, account_id, frequency, anchor_day, next_due, auto_add)
    values ('Netflix', 'expense', 649, 'Bills', b, 'monthly', 15, '2027-01-15', false) returning id into p;
  insert into public.tasks (title, due_date, source) values ('Pay Netflix', '2027-01-15', 'bill:' || p || ':2027-01-15') returning id into t;
  update public.recurring_rules set next_due = '2027-02-15' where id = p;
  assert (select status from public.tasks where id = t) = 'completed', 'bill task closed';
end $$;

-- Another user's habits aren't touched, and can't be read
select set_config('request.jwt.claim.sub', '13131313-1313-1313-1313-131313131313', false);
do $$
begin
  assert (select count(*) from public.habit_logs) = 0, 'no logs for the other user';
  assert (select count(*) from public.tasks) = 0, 'no tasks for the other user';
end $$;
reset role;
