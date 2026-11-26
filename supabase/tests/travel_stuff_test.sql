-- Trips, packing, places, trip expenses and possessions.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'ts@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'ts2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
declare
  t uuid;
  a uuid;
begin
  insert into public.trips (name, start_date, end_date, budget) values ('Goa', current_date + 10, current_date + 14, 25000) returning id into t;
  insert into public.packing_items (trip_id, name) values (t, 'Charger');
  insert into public.places (name, trip_id) values ('Fort', t);
  insert into public.accounts (name, type) values ('Cash', 'cash') returning id into a;
  insert into public.transactions (occurred_on, amount, type, category, account_id, trip_id) values (current_date, 500, 'expense', 'Travel', a, t);
  insert into public.possessions (name, collection, purchase_price, uses) values ('Shoes', 'Sneakers', 3000, 10);
  begin
    insert into public.trips (name, start_date, end_date) values ('Backwards', current_date, current_date - 1);
    assert false, 'trip ending before it starts accepted';
  exception when check_violation then null;
  end;
  -- Deleting the trip keeps the expense, untagged.
  delete from public.trips where id = t;
  assert (select trip_id is null and user_id is not null from public.transactions where amount = 500), 'expense lost its owner or kept the trip';
  assert (select count(*) from public.places where name = 'Fort' and trip_id is null) = 1, 'place not kept';
  assert (select count(*) from public.packing_items) = 0, 'packing not removed with the trip';
  insert into public.trips (name, start_date, end_date) values ('Keep', current_date, current_date) returning id into t;
  perform set_config('test.trip', t::text, false);
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
declare
  a uuid;
begin
  assert (select count(*) from public.trips) = 0, 'B sees A trips';
  assert (select count(*) from public.places) = 0, 'B sees A places';
  assert (select count(*) from public.possessions) = 0, 'B sees A things';
  insert into public.accounts (name, type) values ('B cash', 'cash') returning id into a;
  begin
    insert into public.transactions (occurred_on, amount, type, category, account_id, trip_id) values (current_date, 1, 'expense', 'Travel', a, current_setting('test.trip')::uuid);
    assert false, 'B tagged an expense with A trip';
  exception when foreign_key_violation then null;
  end;
  begin
    insert into public.packing_items (trip_id, name) values (current_setting('test.trip')::uuid, 'Sneaky');
    assert false, 'B packed into A trip';
  exception when foreign_key_violation then null;
  end;
end $$;
reset role;
