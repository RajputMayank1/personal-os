-- Conversations and favors with people.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'pe@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'pe2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
declare
  p uuid;
begin
  insert into public.people (name) values ('Asha') returning id into p;
  insert into public.interactions (person_id, happened_on, kind, note) values (p, current_date, 'call', 'Talked about her new job');
  insert into public.favors (person_id, direction, what, amount, happened_on) values (p, 'i_owe', 'Lunch', 500, current_date);
  begin
    insert into public.favors (person_id, direction, what, happened_on) values (p, 'sideways', 'X', current_date);
    assert false, 'unknown direction accepted';
  exception when check_violation then null;
  end;
  perform set_config('test.person', p::text, false);
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.interactions) = 0, 'B sees A conversations';
  assert (select count(*) from public.favors) = 0, 'B sees A favors';
  begin
    insert into public.interactions (person_id, happened_on) values (current_setting('test.person')::uuid, current_date);
    assert false, 'B logged a conversation with A person';
  exception when insufficient_privilege then null;
  end;
end $$;

-- Deleting the person removes their history.
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
begin
  delete from public.people where id = current_setting('test.person')::uuid;
  assert (select count(*) from public.interactions) = 0, 'conversations left behind';
  assert (select count(*) from public.favors) = 0, 'favors left behind';
end $$;
reset role;
