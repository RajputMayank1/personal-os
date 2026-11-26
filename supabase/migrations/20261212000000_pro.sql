-- Pro: one row per user saying whether, and until when, they have Pro.
-- Only the server (service role) writes it, from verified Razorpay events,
-- except the one-time free trial, which start_pro_trial() grants.

create table public.subscriptions (
  user_id uuid primary key references auth.users (id) on delete cascade,
  provider text not null check (provider in ('razorpay', 'play', 'manual', 'trial')),
  plan text check (plan in ('month', 'year')),
  -- The provider's own status, e.g. created, authenticated, active, pending,
  -- halted, cancelled, completed; 'trial' for the free trial.
  status text not null,
  provider_subscription_id text unique,
  -- Pro is on while this is in the future. Cancelling keeps what was paid for.
  pro_until timestamptz,
  cancel_at_period_end boolean not null default false,
  trial_used boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger subscriptions_updated_at before update on public.subscriptions
  for each row execute function public.set_updated_at();

alter table public.subscriptions enable row level security;
create policy "read own subscription" on public.subscriptions
  for select using (user_id = auth.uid());
-- Read only for users: no insert, update or delete grants.
grant select on public.subscriptions to authenticated;

-- A 7-day free trial, once per account, and not while Pro is already on.
create or replace function public.start_pro_trial() returns timestamptz
language plpgsql security definer set search_path = ''
as $$
declare
  s public.subscriptions;
  v_until timestamptz := now() + interval '7 days';
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  select * into s from public.subscriptions where user_id = auth.uid() for update;
  if found and s.trial_used then raise exception 'Your free trial has already been used'; end if;
  if found and s.pro_until > now() then raise exception 'You already have Pro'; end if;
  insert into public.subscriptions (user_id, provider, status, pro_until, trial_used)
  values (auth.uid(), 'trial', 'trial', v_until, true)
  on conflict (user_id) do update
    set provider = 'trial', status = 'trial', plan = null, provider_subscription_id = null,
        pro_until = v_until, trial_used = true, cancel_at_period_end = false;
  return v_until;
end;
$$;

revoke all on function public.start_pro_trial() from public;
grant execute on function public.start_pro_trial() to authenticated;
