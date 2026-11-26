-- Time entries, goals and key results.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'p@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'p2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
declare
  g uuid;
begin
  insert into public.goals (title, area) values ('Get fit', 'health') returning id into g;
  insert into public.key_results (goal_id, title, start_value, target_value) values (g, 'Run km', 0, 100);
  insert into public.time_entries (label, started_at, deep, goal_id) values ('Study', now() - interval '1 hour', true, g);
  begin
    insert into public.time_entries (label, started_at) values ('Two', now());
    assert false, 'two running timers accepted';
  exception when unique_violation then null;
  end;
  begin
    insert into public.time_entries (label, started_at, ended_at) values ('Long', now() - interval '30 hours', now());
    assert false, 'entry over 24 hours accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.key_results (goal_id, title, start_value, target_value) values (g, 'Flat', 5, 5);
    assert false, 'key result with no change accepted';
  exception when check_violation then null;
  end;
  perform set_config('test.goal', g::text, false);
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.goals) = 0, 'B sees A goals';
  assert (select count(*) from public.key_results) = 0, 'B sees A key results';
  assert (select count(*) from public.time_entries) = 0, 'B sees A time';
  begin
    insert into public.key_results (goal_id, title, start_value, target_value) values (current_setting('test.goal')::uuid, 'Sneaky', 0, 1);
    assert false, 'B added a key result to A goal';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.time_entries (label, started_at, goal_id) values ('Sneaky', now(), current_setting('test.goal')::uuid);
    assert false, 'B linked time to A goal';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
