-- Weight goal: lose, gain or keep your weight, with a target, a weekly pace and
-- the few body details needed to suggest a daily calorie target. It builds on
-- what's already there: weight_goal_kg (target) and calorie_goal (daily target)
-- on user_settings, weight_kg on daily_entries and calories on meals.

alter table public.user_settings
  add column weight_goal_kind text check (weight_goal_kind in ('lose', 'gain', 'maintain')),
  add column weight_goal_start_kg numeric(5, 2) check (weight_goal_start_kg between 20 and 400),
  add column weight_goal_start_date date,
  -- kg a week you aim to lose or gain (0 for maintain).
  add column weight_goal_rate_kg numeric(3, 2) check (weight_goal_rate_kg between 0 and 1.5),
  add column height_cm smallint check (height_cm between 100 and 250),
  add column birth_year smallint check (birth_year between 1900 and 2100),
  add column sex text check (sex in ('male', 'female')),
  add column activity_level text check (activity_level in ('sedentary', 'light', 'moderate', 'active', 'very_active'));

-- What the AI saw on the plate, one entry per food with its portion, so the
-- numbers can be adjusted item by item. Null for meals typed in by hand.
alter table public.meals
  add column items jsonb check (items is null or (jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 20));

-- Food photo estimates get their own daily cap.
alter table public.ai_usage drop constraint ai_usage_kind_check;
alter table public.ai_usage add constraint ai_usage_kind_check check (kind in ('parse', 'review', 'food'));

create or replace function public.bump_ai_usage(p_kind text, p_limit integer)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  n integer;
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if p_kind not in ('parse', 'review', 'food') or p_limit < 1 or p_limit > 100 then
    raise exception 'Invalid request';
  end if;
  insert into public.ai_usage (user_id, day, kind, count)
  values (auth.uid(), current_date, p_kind, 1)
  on conflict (user_id, day, kind) do update set count = public.ai_usage.count + 1
  returning count into n;
  return n <= p_limit;
end;
$$;

revoke all on function public.bump_ai_usage(text, integer) from public;
grant execute on function public.bump_ai_usage(text, integer) to authenticated;
