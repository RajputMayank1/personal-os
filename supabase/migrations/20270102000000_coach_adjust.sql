-- The coach that acts: its "lighten my day" answers get their own daily AI cap.
-- Until this runs, the app falls back to the coach's built-in rules.

-- Keep every kind already allowed, and add 'adjust'.
alter table public.ai_usage drop constraint ai_usage_kind_check;
alter table public.ai_usage add constraint ai_usage_kind_check check (kind in ('parse', 'review', 'food', 'coach', 'adjust'));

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
  if p_kind not in ('parse', 'review', 'food', 'coach', 'adjust') or p_limit < 1 or p_limit > 100 then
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
