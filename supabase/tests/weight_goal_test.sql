-- Weight goal settings, per-item meals and the food AI cap.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'w@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'w2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
declare
  ok boolean;
begin
  update public.user_settings set weight_goal_kind = 'lose', weight_goal_kg = 72, weight_goal_start_kg = 80,
    weight_goal_start_date = current_date, weight_goal_rate_kg = 0.5, height_cm = 175, birth_year = 1996,
    sex = 'male', activity_level = 'light', calorie_goal = 1850;
  assert (select weight_goal_kind from public.user_settings) = 'lose', 'goal not saved';
  begin
    update public.user_settings set weight_goal_kind = 'bulk';
    assert false, 'unknown goal kind accepted';
  exception when check_violation then null;
  end;
  begin
    update public.user_settings set weight_goal_rate_kg = 3;
    assert false, 'reckless pace accepted';
  exception when check_violation then null;
  end;
  begin
    update public.user_settings set activity_level = 'couch';
    assert false, 'unknown activity accepted';
  exception when check_violation then null;
  end;

  insert into public.meals (eaten_on, meal, description, calories, source, items)
  values (current_date, 'lunch', 'Dal, 2 rotis', 390, 'ai_photo',
    '[{"name":"Dal","portion":"1 katori","grams":150,"calories":150,"protein_g":9,"carbs_g":20,"fat_g":4,"qty":1}]');
  begin
    insert into public.meals (eaten_on, description, items) values (current_date, 'Odd', '{"name":"x"}');
    assert false, 'items that are not a list accepted';
  exception when check_violation then null;
  end;

  ok := public.bump_ai_usage('food', 2);
  assert ok, 'first food estimate refused';
  ok := public.bump_ai_usage('food', 2);
  assert ok, 'second food estimate refused';
  ok := public.bump_ai_usage('food', 2);
  assert not ok, 'food cap not enforced';
  assert public.bump_ai_usage('parse', 2), 'food cap counted against quick log';
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select weight_goal_kind from public.user_settings) is null, 'B sees A goal';
  assert (select count(*) from public.meals) = 0, 'B sees A meals';
  assert public.bump_ai_usage('food', 2), 'B shares A food cap';
end $$;

reset role;
