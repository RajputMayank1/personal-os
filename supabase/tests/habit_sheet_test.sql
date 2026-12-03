-- Habit sheet: your own habit columns and each habit's values.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('77777777-7777-7777-7777-777777777777', 'sheet@example.com'),
  ('88888888-8888-8888-8888-888888888888', 'sheet2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '77777777-7777-7777-7777-777777777777', false);

do $$
declare p uuid; h uuid;
begin
  insert into public.habit_properties (name, type, options) values ('Area', 'select', array['Health', 'Mind']) returning id into p;
  insert into public.habits (name, props) values ('Walk', jsonb_build_object(p::text, 'Health')) returning id into h;
  assert (select props->>p::text from public.habits where id = h) = 'Health', 'value kept';
  assert (select props from public.habits where name = 'Walk') is not null;

  -- choices only on choice columns
  begin
    insert into public.habit_properties (name, type, options) values ('Cue', 'text', array['x']);
    assert false, 'options on a text column accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.habit_properties (name, type) values ('  ', 'text');
    assert false, 'blank name accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.habit_properties (name, type) values ('Odd', 'formula');
    assert false, 'unknown type accepted';
  exception when check_violation then null;
  end;
  -- props must be an object, and small
  begin
    update public.habits set props = '[1]'::jsonb where id = h;
    assert false, 'array props accepted';
  exception when check_violation then null;
  end;
  begin
    update public.habits set props = jsonb_build_object('x', repeat('y', 5000)) where id = h;
    assert false, 'huge props accepted';
  exception when check_violation then null;
  end;

  -- up to 8 columns
  for i in 2..8 loop
    insert into public.habit_properties (name, type) values ('Col ' || i, 'number');
  end loop;
  begin
    insert into public.habit_properties (name, type) values ('Ninth', 'number');
    assert false, 'ninth column accepted';
  exception when raise_exception then null;
  end;
end $$;

-- other people can't see or change them
select set_config('request.jwt.claim.sub', '88888888-8888-8888-8888-888888888888', false);
do $$
begin
  assert (select count(*) from public.habit_properties) = 0, 'saw another user''s columns';
  update public.habit_properties set name = 'Hacked';
  insert into public.habit_properties (name, type) values ('Mine', 'checkbox');
  begin
    insert into public.habit_properties (user_id, name, type) values ('77777777-7777-7777-7777-777777777777', 'Sneaky', 'text');
    assert false, 'wrote a column for someone else';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;
do $$
begin
  assert (select count(*) from public.habit_properties where name = 'Hacked') = 0, 'changed another user''s column';
  assert (select count(*) from public.habit_properties where user_id = '77777777-7777-7777-7777-777777777777') = 8;
end $$;

-- deleting the account removes them
delete from auth.users;
do $$ begin assert (select count(*) from public.habit_properties) = 0; end $$;
