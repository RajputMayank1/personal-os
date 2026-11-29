-- AI coach: one saved weekly plan per person per week, and its own daily AI cap.

create table public.coach_plans (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  week_start date not null,
  plan jsonb not null check (jsonb_typeof(plan) = 'object' and pg_column_size(plan) <= 20000),
  created_at timestamptz not null default now(),
  primary key (user_id, week_start)
);

alter table public.coach_plans enable row level security;
create policy "own coach plans" on public.coach_plans
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.coach_plans to authenticated;

-- Keep every kind already allowed, and add 'coach'.
alter table public.ai_usage drop constraint ai_usage_kind_check;
alter table public.ai_usage add constraint ai_usage_kind_check check (kind in ('parse', 'review', 'food', 'coach'));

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
  if p_kind not in ('parse', 'review', 'food', 'coach') or p_limit < 1 or p_limit > 100 then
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
