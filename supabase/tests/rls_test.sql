-- Run after auth_stub.sql and the migrations. Fails loudly on any violation.
\set ON_ERROR_STOP 1
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'a@example.com'),
  ('22222222-2222-2222-2222-222222222222', 'b@example.com');

-- sign-up trigger created profile + settings
do $$ begin
  if (select count(*) from public.profiles) <> 2 then raise exception 'profiles not created'; end if;
  if (select count(*) from public.user_settings) <> 2 then raise exception 'settings not created'; end if;
end $$;

set role authenticated;

-- user A writes data
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
insert into public.accounts (name, type) values ('Cash', 'cash'), ('Bank', 'bank');
insert into public.daily_entries (entry_date, mood) values ('2026-11-22', 4);
insert into public.tasks (title, focus_date) values ('A task', '2026-11-22');
insert into public.transactions (occurred_on, amount, type, category, account_id)
  select '2026-11-22', 250, 'expense', 'Food', id from public.accounts where name = 'Cash';

-- duplicate daily entry is rejected
do $$ begin
  begin
    insert into public.daily_entries (entry_date, mood) values ('2026-11-22', 2);
    raise exception 'duplicate daily entry allowed';
  exception when unique_violation then null; end;
end $$;

-- transfer must have a second, different account and no category
do $$ begin
  begin
    insert into public.transactions (occurred_on, amount, type, category, account_id)
      select '2026-11-22', 10, 'transfer', 'Food', id from public.accounts where name = 'Cash';
    raise exception 'bad transfer allowed';
  exception when check_violation then null; end;
end $$;

-- user B sees nothing of A's
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);
do $$ begin
  if (select count(*) from public.accounts) <> 0 then raise exception 'B sees A accounts'; end if;
  if (select count(*) from public.daily_entries) <> 0 then raise exception 'B sees A entries'; end if;
  if (select count(*) from public.tasks) <> 0 then raise exception 'B sees A tasks'; end if;
  if (select count(*) from public.transactions) <> 0 then raise exception 'B sees A transactions'; end if;
  if (select count(*) from public.profiles) <> 1 then raise exception 'B sees other profiles'; end if;
end $$;

-- B cannot write rows owned by A
do $$ begin
  begin
    insert into public.tasks (user_id, title) values ('11111111-1111-1111-1111-111111111111', 'sneaky');
    raise exception 'B wrote as A';
  exception when insufficient_privilege then null; end;
end $$;

-- B cannot point a transaction at A's account (composite FK)
insert into public.accounts (name, type) values ('B Cash', 'cash');
do $$
declare a_account uuid;
begin
  reset role;
  select id into a_account from public.accounts where name = 'Cash';
  set role authenticated;
  begin
    insert into public.transactions (occurred_on, amount, type, category, account_id)
      values ('2026-11-22', 5, 'expense', 'Food', a_account);
    raise exception 'B used A account';
  exception when foreign_key_violation then null; end;
end $$;

-- B's update on A's rows touches nothing
update public.daily_entries set mood = 1;
reset role;
do $$ begin
  if (select mood from public.daily_entries where user_id = '11111111-1111-1111-1111-111111111111') <> 4 then
    raise exception 'B changed A entry';
  end if;
end $$;

select 'RLS tests passed' as result;
