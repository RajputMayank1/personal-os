-- Health: weight on the daily record, daily goals, and a one-tap water add.

alter table public.daily_entries
  add column weight_kg numeric(5, 2) check (weight_kg between 20 and 400);

alter table public.user_settings
  add column water_goal_ml integer not null default 2500 check (water_goal_ml between 250 and 10000),
  add column steps_goal integer not null default 8000 check (steps_goal between 500 and 100000),
  add column sleep_goal_min integer not null default 480 check (sleep_goal_min between 240 and 720),
  add column weight_goal_kg numeric(5, 2) check (weight_goal_kg between 20 and 400);

-- Adds (or with a negative amount, removes) water for a day in one step, so two
-- quick taps never overwrite each other. Returns the new total for the day.
create or replace function public.add_water(p_date date, p_ml integer)
returns integer
language plpgsql
security invoker
set search_path = public
as $$
declare
  total integer;
begin
  if auth.uid() is null then
    raise exception 'not signed in';
  end if;
  if p_ml is null or p_ml = 0 or abs(p_ml) > 5000 then
    raise exception 'invalid amount';
  end if;
  if p_date is null or p_date > current_date + 1 or p_date < current_date - 3650 then
    raise exception 'invalid date';
  end if;

  insert into public.daily_entries (user_id, entry_date, water_ml)
  values (auth.uid(), p_date, greatest(0, least(20000, p_ml)))
  on conflict (user_id, entry_date) do update
    set water_ml = greatest(0, least(20000, coalesce(daily_entries.water_ml, 0) + p_ml))
  returning water_ml into total;

  return total;
end;
$$;

grant execute on function public.add_water(date, integer) to authenticated;
