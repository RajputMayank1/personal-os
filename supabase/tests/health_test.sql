-- Health: weight checks, goals, and add_water.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('33333333-3333-3333-3333-333333333333', 'h@example.com'),
  ('44444444-4444-4444-4444-444444444444', 'i@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
declare total int;
begin
  -- default goals exist for new users
  assert (select water_goal_ml from public.user_settings) = 2500, 'default water goal';
  assert (select steps_goal from public.user_settings) = 8000, 'default steps goal';

  -- water: creates the day, adds up, never below 0 or above 20 L
  select public.add_water(current_date, 250) into total;
  assert total = 250, format('first glass: %s', total);
  select public.add_water(current_date, 500) into total;
  assert total = 750, format('second add: %s', total);
  select public.add_water(current_date, -1000) into total;
  assert total = 0, format('never negative: %s', total);
  assert (select count(*) from public.daily_entries) = 1, 'one record per day';
  assert (select mood from public.daily_entries) is null, 'water alone does not fill the check-in';

  -- bad input refused
  begin
    perform public.add_water(current_date, 0);
    assert false, 'zero accepted';
  exception when raise_exception then null;
  end;
  begin
    perform public.add_water(current_date + 5, 250);
    assert false, 'future date accepted';
  exception when raise_exception then null;
  end;

  -- weight limits
  update public.daily_entries set weight_kg = 72.35 where entry_date = current_date;
  begin
    update public.daily_entries set weight_kg = 5 where entry_date = current_date;
    assert false, 'impossible weight accepted';
  exception when check_violation then null;
  end;

  -- a check-in save keeps the water and weight
  update public.daily_entries set mood = 4 where entry_date = current_date;
  assert (select weight_kg from public.daily_entries) = 72.35, 'weight kept';
end $$;

-- another user can't see or change it
select set_config('request.jwt.claim.sub', '44444444-4444-4444-4444-444444444444', false);
do $$
declare total int;
begin
  assert (select count(*) from public.daily_entries) = 0, 'B sees A health';
  select public.add_water(current_date, 250) into total;
  assert total = 250, 'B water is separate';
end $$;
reset role;
do $$ begin
  assert (select count(*) from public.daily_entries) = 2, 'two separate records';
end $$;

select 'Health tests passed' as result;
