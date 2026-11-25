-- Life admin items and people.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'l@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'l2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
begin
  insert into public.life_items (kind, title, due_date, repeat_months) values ('insurance', 'Car insurance', current_date + 20, 12);
  insert into public.people (name, birthday_month, birthday_day, contact_every_days) values ('Asha', 11, 30, 14);
  begin
    insert into public.people (name, birthday_month) values ('Half', 3);
    assert false, 'birthday month without day accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.people (name, birth_year) values ('Year only', 1990);
    assert false, 'birth year without birthday accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.life_items (kind, title, due_date) values ('spaceship', 'X', current_date);
    assert false, 'unknown kind accepted';
  exception when check_violation then null;
  end;
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.life_items) = 0, 'B sees A items';
  assert (select count(*) from public.people) = 0, 'B sees A people';
  update public.people set name = 'Hacked';
  reset role;
  assert (select count(*) from public.people where name = 'Hacked') = 0, 'B changed A person';
end $$;
reset role;
