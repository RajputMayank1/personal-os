-- Optional AI features: a daily cap per user so costs stay predictable, and
-- saved weekly reviews so a review is written once, not on every visit.

create table public.ai_usage (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  kind text not null check (kind in ('parse', 'review')),
  count integer not null default 0,
  primary key (user_id, day, kind)
);

-- No direct access: only bump_ai_usage below changes it, so the cap can't be reset.
alter table public.ai_usage enable row level security;

-- Counts one AI call for the signed-in user; false once today's limit is reached.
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
  if p_kind not in ('parse', 'review') or p_limit < 1 or p_limit > 100 then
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

create table public.weekly_reviews (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  week_end date not null,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now(),
  primary key (user_id, week_end)
);

alter table public.weekly_reviews enable row level security;
create policy "own weekly reviews" on public.weekly_reviews
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.weekly_reviews to authenticated;
