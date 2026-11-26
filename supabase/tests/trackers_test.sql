-- Custom trackers and their daily entries.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 't@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 't2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
declare
  t uuid;
begin
  insert into public.trackers (name, fields) values ('Coffee', '[{"id":"f1","label":"Cups","type":"number"}]') returning id into t;
  insert into public.tracker_entries (tracker_id, entry_date, data) values (t, current_date, '{"f1": 2}');
  begin
    insert into public.trackers (name, fields) values ('Empty', '[]');
    assert false, 'tracker with no fields accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.tracker_entries (tracker_id, entry_date, data) values (t, current_date - 1, '[1]');
    assert false, 'non-object entry accepted';
  exception when check_violation then null;
  end;
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
declare
  other uuid;
begin
  assert (select count(*) from public.trackers) = 0, 'B sees A trackers';
  assert (select count(*) from public.tracker_entries) = 0, 'B sees A entries';
  reset role;
  select id into other from public.trackers where name = 'Coffee';
  set role authenticated;
  begin
    insert into public.tracker_entries (tracker_id, entry_date, data) values (other, current_date - 2, '{"f1": 9}');
    assert false, 'B wrote to A tracker';
  exception when foreign_key_violation or insufficient_privilege then null;
  end;
end $$;
reset role;
