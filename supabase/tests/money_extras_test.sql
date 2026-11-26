-- Savings goals, debts, assets, net worth snapshots and subscriptions.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'm@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'm2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
begin
  insert into public.savings_goals (name, target_amount, saved_amount) values ('Trip', 60000, 1000);
  insert into public.debts (name, kind, balance, interest_rate, min_payment) values ('Card', 'credit_card', 50000, 36, 2500);
  insert into public.assets (name, kind, value) values ('Gold', 'gold', 100000);
  insert into public.net_worth_snapshots (month, assets, liabilities) values (date_trunc('month', current_date)::date, 100000, 50000);
  begin
    insert into public.net_worth_snapshots (month, assets, liabilities) values (current_date - extract(day from current_date)::int + 2, 1, 1);
    assert false, 'snapshot not on the 1st accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.savings_goals (name, target_amount) values ('Zero', 0);
    assert false, 'zero target accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.debts (name, balance, interest_rate) values ('Neg', -5, 1);
    assert false, 'negative debt accepted';
  exception when check_violation then null;
  end;
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.savings_goals) = 0, 'B sees A goals';
  assert (select count(*) from public.debts) = 0, 'B sees A debts';
  assert (select count(*) from public.assets) = 0, 'B sees A assets';
  assert (select count(*) from public.net_worth_snapshots) = 0, 'B sees A net worth';
  update public.debts set balance = 0;
  reset role;
  assert (select balance from public.debts where name = 'Card') = 50000, 'B changed A debt';
end $$;
reset role;
