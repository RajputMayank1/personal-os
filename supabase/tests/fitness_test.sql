-- Fitness goals and workout logs.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('55555555-5555-5555-5555-555555555555', 'f@example.com'),
  ('66666666-6666-6666-6666-666666666666', 'g@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '55555555-5555-5555-5555-555555555555', false);

do $$
declare g uuid;
begin
  insert into public.fitness_goals (goal_text, category, level, days_per_week, minutes, start_date, end_date)
  values ('Lose 3 kg', 'lose_weight', 'beginner', 3, 20, current_date, current_date + 13)
  returning id into g;

  -- only one active goal
  begin
    insert into public.fitness_goals (goal_text, category, level, days_per_week, minutes, start_date, end_date)
    values ('Second', 'core', 'beginner', 3, 20, current_date, current_date + 6);
    assert false, 'two active goals accepted';
  exception when unique_violation then null;
  end;

  -- bad values refused
  begin
    insert into public.fitness_goals (goal_text, category, level, days_per_week, minutes, start_date, end_date, active)
    values ('x', 'core', 'beginner', 3, 25, current_date, current_date + 6, false);
    assert false, 'odd minutes accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.fitness_goals (goal_text, category, level, days_per_week, minutes, start_date, end_date, active)
    values ('x', 'core', 'beginner', 3, 20, current_date, current_date - 1, false);
    assert false, 'end before start accepted';
  exception when check_violation then null;
  end;

  -- home by default, gym allowed, nothing else
  assert (select place from public.fitness_goals where id = g) = 'home', 'place should default to home';
  update public.fitness_goals set place = 'gym' where id = g;
  begin
    update public.fitness_goals set place = 'park' where id = g;
    assert false, 'unknown place accepted';
  exception when check_violation then null;
  end;

  -- one log per day per goal
  insert into public.workout_logs (goal_id, done_on) values (g, current_date);
  begin
    insert into public.workout_logs (goal_id, done_on) values (g, current_date);
    assert false, 'duplicate log accepted';
  exception when unique_violation then null;
  end;

  -- ending a goal allows a new one; deleting a goal removes its logs
  update public.fitness_goals set active = false where id = g;
  insert into public.fitness_goals (goal_text, category, level, days_per_week, minutes, start_date, end_date)
  values ('Abs', 'core', 'intermediate', 4, 30, current_date, current_date + 29);
  delete from public.fitness_goals where id = g;
  assert (select count(*) from public.workout_logs) = 0, 'logs kept after goal deleted';
end $$;

-- another user can't see the goal or log against it
select set_config('request.jwt.claim.sub', '66666666-6666-6666-6666-666666666666', false);
do $$
declare other uuid;
begin
  assert (select count(*) from public.fitness_goals) = 0, 'B sees A goals';
  reset role;
  select id into other from public.fitness_goals limit 1;
  set role authenticated;
  begin
    insert into public.workout_logs (goal_id, done_on) values (other, current_date);
    assert false, 'B logged against A goal';
  exception when foreign_key_violation or insufficient_privilege then null;
  end;
end $$;
reset role;
