-- Pro extras: barcode food logging, more streak freezes (and freezes for the
-- daily check-in streak), automatic streak protection, and a privacy PIN.

-- Meals can come from a scanned barcode (Open Food Facts).
alter table public.meals drop constraint meals_source_check;
alter table public.meals add constraint meals_source_check check (source in ('manual', 'ai_photo', 'ai_text', 'barcode'));

-- Habit freezes: the app allows 2 a month on the free plan and 5 with Pro.
-- This is the backstop, so it allows the Pro number.
create or replace function public.check_habit_log()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.status <> 'pause' and new.log_date > current_date + 1 then
    raise exception 'You can only log today or earlier';
  end if;
  if new.status = 'pause' and new.log_date > current_date + 90 then
    raise exception 'Pauses can be up to 90 days ahead';
  end if;
  if new.status = 'freeze' and (
    select count(*) from public.habit_logs l
    where l.habit_id = new.habit_id and l.status = 'freeze' and l.id <> new.id
      and date_trunc('month', l.log_date) = date_trunc('month', new.log_date)
  ) >= 5 then
    raise exception 'No streak freezes left this month';
  end if;
  return new;
end;
$$;

-- A missed check-in day that keeps the check-in streak going.
create table public.checkin_freezes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  freeze_date date not null,
  -- auto: used by streak protection rather than by tapping "Use a freeze".
  auto boolean not null default false,
  created_at timestamptz not null default now(),
  unique (user_id, freeze_date)
);

-- The app allows 1 a month on the free plan and 3 with Pro; this is the backstop.
create or replace function public.check_checkin_freeze()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.freeze_date > current_date + 1 then
    raise exception 'You can only freeze a day that has passed';
  end if;
  if (
    select count(*) from public.checkin_freezes f
    where f.user_id = new.user_id and f.id <> new.id
      and date_trunc('month', f.freeze_date) = date_trunc('month', new.freeze_date)
  ) >= 3 then
    raise exception 'No streak freezes left this month';
  end if;
  return new;
end;
$$;

create trigger checkin_freezes_check before insert or update on public.checkin_freezes
  for each row execute function public.check_checkin_freeze();

alter table public.checkin_freezes enable row level security;
create policy "own checkin freezes" on public.checkin_freezes
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, delete on public.checkin_freezes to authenticated;

-- Streak protection (Pro): a missed day uses a freeze by itself.
alter table public.user_settings add column auto_freeze boolean not null default true;

-- Privacy PIN. Only these functions touch the table: users can't read the
-- hash, and wrong guesses are slowed down here, not in the app.
create table public.privacy_pins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  pin_hash text not null,
  pin_length smallint not null check (pin_length between 4 and 8),
  -- Lock again after the app has been in the background this long. 0: straight away.
  lock_minutes smallint not null default 1 check (lock_minutes between 0 and 240),
  failed smallint not null default 0,
  locked_until timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.privacy_pins enable row level security;
-- No policies and no grants: only the security definer functions below.

-- pgcrypto lives in "extensions" on Supabase and in "public" on plain Postgres.
create or replace function public.privacy_pin_status() returns jsonb
language sql stable security definer set search_path = public, extensions
as $$
  select coalesce(
    (select jsonb_build_object('enabled', true, 'length', pin_length, 'lock_minutes', lock_minutes, 'version', floor(extract(epoch from updated_at) * 1000)::bigint)
     from public.privacy_pins where user_id = auth.uid()),
    jsonb_build_object('enabled', false)
  );
$$;

-- Sets or changes the PIN (or, with p_new null, the lock timing). Changing it
-- needs the current PIN; false means that PIN was wrong.
create or replace function public.set_privacy_pin(p_new text, p_current text default null, p_lock_minutes int default null) returns boolean
language plpgsql security definer set search_path = public, extensions
as $$
declare
  r public.privacy_pins;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if p_new is not null and p_new !~ '^[0-9]{4,8}$' then raise exception 'A PIN is 4 to 8 digits'; end if;
  select * into r from public.privacy_pins where user_id = auth.uid() for update;
  if found then
    if r.locked_until > now() then raise exception 'Too many wrong PINs. Wait a few minutes'; end if;
    if p_current is null or crypt(p_current, r.pin_hash) <> r.pin_hash then
      update public.privacy_pins set failed = failed + 1,
        locked_until = case when (failed + 1) % 5 = 0 then now() + least(60, 5 * ((failed + 1) / 5)) * interval '1 minute' else locked_until end
      where user_id = auth.uid();
      return false; -- not raised, so the wrong try still counts
    end if;
    update public.privacy_pins set
      pin_hash = case when p_new is null then pin_hash else crypt(p_new, gen_salt('bf', 8)) end,
      pin_length = case when p_new is null then pin_length else char_length(p_new) end,
      lock_minutes = coalesce(p_lock_minutes, lock_minutes),
      failed = 0, locked_until = null, updated_at = now()
    where user_id = auth.uid();
    return true;
  else
    if p_new is null then raise exception 'Choose a PIN'; end if;
    insert into public.privacy_pins (user_id, pin_hash, pin_length, lock_minutes)
    values (auth.uid(), crypt(p_new, gen_salt('bf', 8)), char_length(p_new), coalesce(p_lock_minutes, 1));
    return true;
  end if;
end;
$$;

-- When to lock again. No PIN needed: a longer delay doesn't open a locked app.
create or replace function public.set_privacy_lock_minutes(p_lock_minutes int) returns void
language plpgsql security definer set search_path = public, extensions
as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  update public.privacy_pins set lock_minutes = p_lock_minutes, updated_at = now() where user_id = auth.uid();
end;
$$;

-- Checks a PIN. After 5 wrong tries in a row it waits 5 minutes, then 10, up to an hour.
create or replace function public.verify_privacy_pin(p_pin text) returns jsonb
language plpgsql security definer set search_path = public, extensions
as $$
declare
  r public.privacy_pins;
  n int;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  select * into r from public.privacy_pins where user_id = auth.uid() for update;
  if not found then return jsonb_build_object('ok', true); end if;
  if r.locked_until > now() then
    return jsonb_build_object('ok', false, 'wait', ceil(extract(epoch from r.locked_until - now())));
  end if;
  if p_pin is not null and crypt(p_pin, r.pin_hash) = r.pin_hash then
    update public.privacy_pins set failed = 0, locked_until = null where user_id = auth.uid();
    return jsonb_build_object('ok', true);
  end if;
  n := r.failed + 1;
  update public.privacy_pins set failed = n,
    locked_until = case when n % 5 = 0 then now() + least(60, 5 * (n / 5)) * interval '1 minute' else null end
  where user_id = auth.uid();
  return jsonb_build_object('ok', false, 'left', 5 - n % 5, 'wait', case when n % 5 = 0 then least(60, 5 * (n / 5)) * 60 else 0 end);
end;
$$;

-- Turns the PIN off, with the PIN.
create or replace function public.remove_privacy_pin(p_pin text) returns boolean
language plpgsql security definer set search_path = public, extensions
as $$
declare
  ok boolean;
begin
  ok := (public.verify_privacy_pin(p_pin) ->> 'ok')::boolean;
  if ok then delete from public.privacy_pins where user_id = auth.uid(); end if;
  return ok;
end;
$$;

-- Forgot the PIN: signing in again (password, Google or an email link) within
-- the last 10 minutes proves it's you, and turns the PIN off.
create or replace function public.reset_privacy_pin_after_sign_in() returns boolean
language plpgsql security definer set search_path = public, extensions
as $$
declare
  signed_in bigint;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  select max((a ->> 'timestamp')::bigint) into signed_in
  from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) a;
  if signed_in is null or signed_in < extract(epoch from now()) - 600 then return false; end if;
  delete from public.privacy_pins where user_id = auth.uid();
  return true;
end;
$$;

revoke all on function public.privacy_pin_status() from public;
revoke all on function public.set_privacy_pin(text, text, int) from public;
revoke all on function public.set_privacy_lock_minutes(int) from public;
revoke all on function public.verify_privacy_pin(text) from public;
revoke all on function public.remove_privacy_pin(text) from public;
revoke all on function public.reset_privacy_pin_after_sign_in() from public;
grant execute on function public.privacy_pin_status() to authenticated;
grant execute on function public.set_privacy_pin(text, text, int) to authenticated;
grant execute on function public.set_privacy_lock_minutes(int) to authenticated;
grant execute on function public.verify_privacy_pin(text) to authenticated;
grant execute on function public.remove_privacy_pin(text) to authenticated;
grant execute on function public.reset_privacy_pin_after_sign_in() to authenticated;
