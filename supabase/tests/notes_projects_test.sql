-- Notes, projects (with sub-projects), nested project tasks and time goals.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'np@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'np2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
declare
  p uuid;
  sub uuid;
  t uuid;
  st uuid;
begin
  insert into public.projects (name, emoji) values ('Launch app', '🚀') returning id into p;
  insert into public.projects (name, parent_id) values ('Marketing', p) returning id into sub;
  insert into public.tasks (title, project_id) values ('Write store listing', p) returning id into t;
  insert into public.tasks (title, project_id, parent_id) values ('Screenshots', p, t) returning id into st;
  insert into public.tasks (title, project_id, parent_id) values ('Phone shots', p, st);
  insert into public.notes (title, body, labels, project_id) values ('Ideas', 'Dark mode first', '{work}', p);
  insert into public.notes (items, color, pinned) values ('[{"text":"Milk","done":false}]', 'yellow', true);
  insert into public.time_goals (label, daily_min) values ('Meditation', 15);
  begin
    insert into public.notes (color) values ('neon');
    assert false, 'unknown note colour accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.notes (items) values ('{"text":"x"}');
    assert false, 'checklist that is not a list accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.projects (name, start_date, due_date) values ('Backwards', current_date, current_date - 1);
    assert false, 'project due before it starts accepted';
  exception when check_violation then null;
  end;
  begin
    update public.projects set parent_id = id where id = p;
    assert false, 'project inside itself accepted';
  exception when check_violation then null;
  end;
  -- Deleting a task removes its subtasks; deleting the project removes its
  -- sub-projects and tasks but keeps the note, unlinked.
  delete from public.tasks where id = st;
  assert (select count(*) from public.tasks where project_id = p) = 1, 'subtasks not removed with their task';
  delete from public.projects where id = p;
  assert (select count(*) from public.projects) = 0, 'sub-project not removed with its project';
  assert (select count(*) from public.tasks) = 0, 'project tasks not removed';
  assert (select project_id is null from public.notes where title = 'Ideas'), 'note not kept or still linked';
  insert into public.projects (name) values ('Keep') returning id into p;
  insert into public.tasks (title, project_id) values ('Mine', p) returning id into t;
  perform set_config('test.project', p::text, false);
  perform set_config('test.task', t::text, false);
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.projects) = 0, 'B sees A projects';
  assert (select count(*) from public.notes) = 0, 'B sees A notes';
  assert (select count(*) from public.time_goals) = 0, 'B sees A time goals';
  begin
    insert into public.tasks (title, project_id) values ('Sneaky', current_setting('test.project')::uuid);
    assert false, 'B added a task to A project';
  exception when foreign_key_violation then null;
  end;
  begin
    insert into public.tasks (title, parent_id) values ('Sneaky', current_setting('test.task')::uuid);
    assert false, 'B added a subtask under A task';
  exception when foreign_key_violation then null;
  end;
  begin
    insert into public.projects (name, parent_id) values ('Sneaky', current_setting('test.project')::uuid);
    assert false, 'B added a sub-project under A project';
  exception when foreign_key_violation then null;
  end;
  begin
    insert into public.notes (body, project_id) values ('x', current_setting('test.project')::uuid);
    assert false, 'B linked a note to A project';
  exception when foreign_key_violation then null;
  end;
end $$;
reset role;
