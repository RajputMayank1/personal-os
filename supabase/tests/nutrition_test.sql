-- Meals, drinks, fasts, grocery list and pantry.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'n@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'n2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
begin
  insert into public.meals (eaten_on, meal, description, calories, protein_g) values (current_date, 'lunch', 'Dal rice', 450, 15);
  insert into public.drinks (drunk_on, drunk_at, kind, label, caffeine_mg) values (current_date, '09:00', 'caffeine', 'Coffee', 95);
  insert into public.drinks (drunk_on, kind, label, alcohol_units) values (current_date, 'alcohol', 'Beer', 1.3);
  insert into public.fasts (started_at, target_hours) values (now() - interval '2 hours', 16);
  insert into public.grocery_items (name, quantity) values ('Milk', '2 L');
  insert into public.pantry_items (name, quantity, unit, low_at) values ('Rice', 5, 'kg', 1);
  begin
    insert into public.fasts (started_at, target_hours) values (now(), 16);
    assert false, 'two running fasts accepted';
  exception when unique_violation then null;
  end;
  begin
    insert into public.drinks (drunk_on, kind, label, alcohol_units) values (current_date, 'caffeine', 'Odd', 1);
    assert false, 'caffeine drink with alcohol units accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.meals (eaten_on, meal, description) values (current_date, 'brunch', 'X');
    assert false, 'unknown meal accepted';
  exception when check_violation then null;
  end;
  update public.user_settings set calorie_goal = 2000, caffeine_cutoff = '14:00';
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.meals) = 0, 'B sees A meals';
  assert (select count(*) from public.drinks) = 0, 'B sees A drinks';
  assert (select count(*) from public.fasts) = 0, 'B sees A fasts';
  assert (select count(*) from public.grocery_items) = 0, 'B sees A groceries';
  assert (select count(*) from public.pantry_items) = 0, 'B sees A pantry';
  -- B can run their own fast while A has one running.
  insert into public.fasts (started_at, target_hours) values (now(), 12);
  update public.pantry_items set quantity = 0;
  reset role;
  assert (select quantity from public.pantry_items where name = 'Rice') = 5, 'B changed A pantry';
end $$;
reset role;
