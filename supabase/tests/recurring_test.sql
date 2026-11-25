-- Recurring rules: date maths, catch-up generation, idempotency, isolation.
\set ON_ERROR_STOP 1
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'a@example.com'),
  ('22222222-2222-2222-2222-222222222222', 'b@example.com');

do $$ begin
  -- month-end anchors keep their day where the month allows
  assert public.recurring_next_date('2026-01-31', 'monthly', 31) = '2026-02-28', 'jan31 -> feb28';
  assert public.recurring_next_date('2026-02-28', 'monthly', 31) = '2026-03-31', 'feb28 -> mar31';
  assert public.recurring_next_date('2028-01-31', 'monthly', 31) = '2028-02-29', 'leap feb';
  assert public.recurring_next_date('2026-12-05', 'monthly', 5) = '2027-01-05', 'year end';
  assert public.recurring_next_date('2028-02-29', 'yearly', 29) = '2029-02-28', 'yearly leap';
  assert public.recurring_next_date('2026-11-30', 'weekly', 1) = '2026-12-07', 'weekly';
end $$;

set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
insert into public.accounts (name, type) values ('Bank', 'bank'), ('Cash', 'cash');

insert into public.recurring_rules (name, type, amount, category, account_id, frequency, anchor_day, next_due)
  select 'Rent', 'expense', 15000, 'Rent', id, 'monthly', 1, '2026-09-01' from public.accounts where name = 'Bank';
insert into public.recurring_rules (name, type, amount, category, account_id, frequency, anchor_day, next_due, auto_add)
  select 'Electricity', 'expense', 1200, 'Bills', id, 'monthly', 10, '2026-11-10', false from public.accounts where name = 'Bank';
insert into public.recurring_rules (name, type, amount, category, account_id, frequency, anchor_day, next_due, paused)
  select 'Gym', 'expense', 999, 'Health', id, 'monthly', 5, '2026-10-05', true from public.accounts where name = 'Bank';
insert into public.recurring_rules (name, type, amount, category, account_id, frequency, anchor_day, next_due, end_date)
  select 'Course EMI', 'expense', 2000, 'Education', id, 'monthly', 15, '2026-10-15', '2026-10-31' from public.accounts where name = 'Bank';

do $$
declare n int;
begin
  select count(*) into n from public.generate_due_recurring('2026-11-22');
  assert n = 4, format('expected 4 created (3 rent + 1 emi), got %s', n);
  -- running again creates nothing
  select count(*) into n from public.generate_due_recurring('2026-11-22');
  assert n = 0, format('second run created %s', n);
  assert (select next_due from public.recurring_rules where name = 'Rent') = '2026-12-01', 'rent moved on';
  assert (select count(*) from public.transactions where description = 'Gym') = 0, 'paused rule ran';
  assert (select count(*) from public.transactions where description = 'Electricity') = 0, 'reminder-only rule ran';
  assert (select count(*) from public.transactions where description = 'Course EMI') = 1, 'end date ignored';
end $$;

-- confirm and skip for reminder-only rules
do $$
declare rid uuid := (select id from public.recurring_rules where name = 'Electricity');
begin
  perform public.confirm_recurring(rid);
  assert (select count(*) from public.transactions where description = 'Electricity' and occurred_on = '2026-11-10') = 1, 'confirm adds';
  assert (select next_due from public.recurring_rules where id = rid) = '2026-12-10', 'confirm moves on';
  perform public.skip_recurring(rid);
  assert (select next_due from public.recurring_rules where id = rid) = '2027-01-10', 'skip moves on';
  assert (select count(*) from public.transactions where description = 'Electricity') = 1, 'skip adds nothing';
end $$;

-- budgets: one per category and one overall
insert into public.budgets (category, monthly_limit) values ('Food', 8000), (null, 40000);
do $$ begin
  begin
    insert into public.budgets (category, monthly_limit) values (null, 1);
    raise exception 'second overall budget allowed';
  exception when unique_violation then null; end;
end $$;

-- user B sees and generates nothing of A's
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);
do $$
declare n int;
begin
  assert (select count(*) from public.recurring_rules) = 0, 'B sees A rules';
  assert (select count(*) from public.budgets) = 0, 'B sees A budgets';
  select count(*) into n from public.generate_due_recurring('2027-06-01');
  assert n = 0, 'B generated A transactions';
  perform public.skip_recurring((select id from public.recurring_rules limit 1));
end $$;
reset role;
do $$ begin
  assert (select next_due from public.recurring_rules where name = 'Rent') = '2026-12-01', 'B moved A rule';
end $$;

-- generate_due_recurring_now() uses the user's own timezone for "today".
set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
update public.profiles set timezone = 'Pacific/Kiritimati';  -- UTC+14: already "tomorrow" for most of the world
insert into public.recurring_rules (name, type, amount, category, account_id, frequency, anchor_day, next_due)
  select 'Phone', 'expense', 299, 'Bills', id, 'monthly', 1,
    (now() at time zone 'Pacific/Kiritimati')::date from public.accounts where name = 'Bank';
do $$
declare n int;
begin
  select count(*) into n from public.generate_due_recurring_now() where description = 'Phone';
  assert n = 1, format('now: expected 1 Phone payment, got %s', n);
  select count(*) into n from public.generate_due_recurring_now();
  assert n = 0, 'now: second call created more';
  assert (select occurred_on from public.transactions where description = 'Phone') = (now() at time zone 'Pacific/Kiritimati')::date,
    'now: used the wrong local date';
end $$;
reset role;

select 'Recurring tests passed' as result;
