-- Coach plans are private, and the coach has its own AI cap.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'c@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'c2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
begin
  insert into public.coach_plans (week_start, plan) values (current_date, '{"summary":"Hi","plan":[]}');
  begin
    insert into public.coach_plans (week_start, plan) values (current_date + 7, '["not an object"]');
    assert false, 'plan that is not an object accepted';
  exception when check_violation then null;
  end;
  assert public.bump_ai_usage('coach', 1), 'first coach run refused';
  assert not public.bump_ai_usage('coach', 1), 'coach cap not enforced';
  assert public.bump_ai_usage('review', 1), 'coach cap counted against reviews';
  assert public.bump_ai_usage('food', 1), 'food kind lost';
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.coach_plans) = 0, 'B sees A plans';
  insert into public.coach_plans (user_id, week_start, plan) values ('99999999-9999-9999-9999-999999999999', current_date + 14, '{}');
  assert false, 'B wrote a plan for A';
exception when insufficient_privilege or check_violation then null;
end $$;

reset role;
