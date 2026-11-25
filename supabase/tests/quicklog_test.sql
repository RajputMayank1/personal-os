-- AI usage cap and weekly reviews.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'q@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'q2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);

do $$
begin
  assert public.bump_ai_usage('parse', 2), 'first call allowed';
  assert public.bump_ai_usage('parse', 2), 'second call allowed';
  assert not public.bump_ai_usage('parse', 2), 'third call blocked';
  assert public.bump_ai_usage('review', 1), 'separate counter per kind';

  -- the counter can't be read or reset directly
  begin
    delete from public.ai_usage;
    assert (select count(*) from public.ai_usage) = 0, 'rows visible';
  exception when insufficient_privilege then null;
  end;
  assert not public.bump_ai_usage('parse', 2), 'still blocked after delete attempt';

  begin
    perform public.bump_ai_usage('other', 2);
    assert false, 'unknown kind accepted';
  exception when raise_exception then null;
  end;

  insert into public.weekly_reviews (week_end, body) values (current_date, 'A good week.');
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.weekly_reviews) = 0, 'B sees A review';
  assert public.bump_ai_usage('parse', 2), 'B has its own limit';
end $$;
reset role;
