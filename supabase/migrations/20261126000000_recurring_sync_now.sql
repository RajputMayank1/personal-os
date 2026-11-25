-- Lets the app catch up recurring payments in the same moment it loads your
-- profile, instead of waiting for the profile first to learn your local date.

create or replace function public.generate_due_recurring_now()
returns setof public.transactions
language sql
security invoker
set search_path = public
as $$
  select *
  from public.generate_due_recurring(
    (now() at time zone coalesce(
      (select timezone from public.profiles where user_id = auth.uid()),
      'Asia/Kolkata'
    ))::date
  );
$$;

grant execute on function public.generate_due_recurring_now() to authenticated;
