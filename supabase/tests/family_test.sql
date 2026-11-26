-- Family mode: a shared household with a grocery list and to-dos.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'fa@example.com'),
  ('22222222-2222-2222-2222-222222222222', 'fb@example.com'),
  ('33333333-3333-3333-3333-333333333333', 'fc@example.com');

set role authenticated;
-- A creates a household and adds to the lists.
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
do $$
declare
  hid uuid;
begin
  hid := public.create_household('Home', 'Asha');
  assert (select role from public.household_members where user_id = auth.uid()) = 'owner', 'creator is not owner';
  insert into public.household_items (household_id, kind, title) values (hid, 'grocery', 'Milk');
  insert into public.household_items (household_id, kind, title, assigned_to) values (hid, 'todo', 'Pay rent', auth.uid());
  begin
    perform public.create_household('Second', 'Asha');
    assert false, 'joined two households';
  exception when raise_exception then null;
  end;
  -- Can't hand a to-do to someone outside the household.
  begin
    insert into public.household_items (household_id, kind, title, assigned_to)
    values (hid, 'todo', 'X', '33333333-3333-3333-3333-333333333333');
    assert false, 'assigned to an outsider';
  exception when foreign_key_violation then null;
  end;
  -- Membership can't be written directly.
  begin
    insert into public.household_members (household_id, user_id, display_name) values (hid, '33333333-3333-3333-3333-333333333333', 'C');
    assert false, 'added a member directly';
  exception when insufficient_privilege then null;
  end;
  perform set_config('test.code', (select invite_code from public.households), false);
  perform set_config('test.hid', hid::text, false);
end $$;

-- C is not in it and sees nothing.
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);
do $$
begin
  assert (select count(*) from public.households) = 0, 'outsider sees household';
  assert (select count(*) from public.household_items) = 0, 'outsider sees items';
  assert (select count(*) from public.household_members) = 0, 'outsider sees members';
  begin
    insert into public.household_items (household_id, kind, title) values (current_setting('test.hid')::uuid, 'grocery', 'Spam');
    assert false, 'outsider added an item';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.join_household('WRONGCODE1', 'C');
    assert false, 'joined with a wrong code';
  exception when raise_exception then null;
  end;
  begin
    perform public.reset_household_code();
    assert false, 'outsider reset the code';
  exception when raise_exception then null;
  end;
end $$;

-- B joins with the code (any case), sees and ticks the shared lists.
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  perform public.join_household(lower(current_setting('test.code')), 'Ben');
  assert (select count(*) from public.household_members) = 2, 'B does not see both members';
  assert (select count(*) from public.household_items) = 2, 'B does not see shared items';
  update public.household_items set done_at = now(), done_by = auth.uid() where title = 'Milk';
  -- A member can't make themselves owner or rename someone else.
  begin
    update public.household_members set role = 'owner' where user_id = auth.uid();
    assert false, 'member promoted themselves';
  exception when insufficient_privilege then null;
  end;
  update public.household_members set display_name = 'Hacked' where user_id = '11111111-1111-1111-1111-111111111111';
  assert (select display_name from public.household_members where user_id = '11111111-1111-1111-1111-111111111111') = 'Asha', 'renamed someone else';
  -- Only the owner can rename the household or remove people.
  update public.households set name = 'Mine';
  assert (select name from public.households) = 'Home', 'member renamed household';
  begin
    perform public.remove_household_member('11111111-1111-1111-1111-111111111111');
    assert false, 'member removed the owner';
  exception when raise_exception then null;
  end;
end $$;

-- A resets the code; the owner leaves and B takes over; A's to-do goes back to anyone.
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
do $$
declare
  old text := current_setting('test.code');
begin
  assert public.reset_household_code() <> old, 'code did not change';
  assert (select done_by from public.household_items where title = 'Milk') = '22222222-2222-2222-2222-222222222222', 'tick not shared';
  perform public.leave_household();
  assert (select count(*) from public.households) = 0, 'still sees household after leaving';
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  assert (select role from public.household_members where user_id = auth.uid()) = 'owner', 'B not promoted';
  assert (select assigned_to from public.household_items where title = 'Pay rent') is null, 'to-do still assigned to leaver';
end $$;

-- B deletes their account: the now-empty household goes too.
reset role;
delete from auth.users where id = '22222222-2222-2222-2222-222222222222';
do $$
begin
  assert (select count(*) from public.households) = 0, 'empty household left behind';
  assert (select count(*) from public.household_items) = 0, 'items left behind';
end $$;
