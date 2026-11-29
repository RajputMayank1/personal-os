-- Habits and habit logs.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('77777777-7777-7777-7777-777777777777', 'hab@example.com'),
  ('88888888-8888-8888-8888-888888888888', 'hab2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '77777777-7777-7777-7777-777777777777', false);

do $$
declare h uuid; m date := date_trunc('month', current_date)::date;
begin
  insert into public.habits (name, emoji, days, start_date) values ('Read 10 pages', '📚', 127, m - 40) returning id into h;

  -- bad values refused
  begin
    insert into public.habits (name, days) values ('x', 0);
    assert false, 'no days accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.habit_logs (habit_id, log_date, status, reason) values (h, current_date, 'done', 'sick');
    assert false, 'reason on done accepted';
  exception when check_violation then null;
  end;

  -- one log per day
  insert into public.habit_logs (habit_id, log_date, status) values (h, current_date, 'done');
  begin
    insert into public.habit_logs (habit_id, log_date, status) values (h, current_date, 'skip');
    assert false, 'two logs one day';
  exception when unique_violation then null;
  end;

  -- only pauses in the future
  begin
    insert into public.habit_logs (habit_id, log_date, status) values (h, current_date + 5, 'done');
    assert false, 'future done accepted';
  exception when raise_exception then null;
  end;
  insert into public.habit_logs (habit_id, log_date, status, reason) values (h, current_date + 5, 'pause', 'travel');

  -- five freezes a month at most (the app allows 2, or 5 with Pro)
  insert into public.habit_logs (habit_id, log_date, status) values (h, m - 10, 'freeze'), (h, m - 11, 'freeze'), (h, m - 12, 'freeze'), (h, m - 13, 'freeze'), (h, m - 14, 'freeze');
  begin
    insert into public.habit_logs (habit_id, log_date, status) values (h, m - 15, 'freeze');
    assert false, 'sixth freeze accepted';
  exception when raise_exception then null;
  end;

  -- deleting a habit removes its logs
  delete from public.habits where id = h;
  assert (select count(*) from public.habit_logs) = 0, 'logs kept';
  insert into public.habits (name) values ('Walk');
end $$;

select set_config('request.jwt.claim.sub', '88888888-8888-8888-8888-888888888888', false);
do $$
declare other uuid;
begin
  assert (select count(*) from public.habits) = 0, 'B sees A habits';
  reset role;
  select id into other from public.habits limit 1;
  set role authenticated;
  begin
    insert into public.habit_logs (habit_id, log_date, status) values (other, current_date, 'done');
    assert false, 'B logged A habit';
  exception when foreign_key_violation or insufficient_privilege then null;
  end;
end $$;
reset role;
