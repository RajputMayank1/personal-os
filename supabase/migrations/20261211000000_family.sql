-- Family mode: a household you share with the people you live with. Members
-- share a grocery list and a to-do list. Nothing else in the app is shared:
-- everyone's check-ins, money, health and journal stay private.
-- Each person can be in one household at a time. Joining, leaving and invite
-- codes go through the functions below so the rules can't be skipped.

create table public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 60),
  invite_code text not null unique,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create table public.household_members (
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid not null unique references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 40),
  role text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  primary key (household_id, user_id)
);

create table public.household_items (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  kind text not null check (kind in ('grocery', 'todo')),
  title text not null check (char_length(title) between 1 and 120),
  quantity text check (char_length(quantity) <= 30),
  due_on date,
  assigned_to uuid,
  done_at timestamptz,
  done_by uuid references auth.users (id) on delete set null,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  -- Only someone in the household can be given a to-do; it goes back to
  -- "anyone" if they leave.
  foreign key (household_id, assigned_to) references public.household_members (household_id, user_id) on delete set null (assigned_to)
);
create index household_items_list on public.household_items (household_id, kind, done_at);

-- The signed-in person's household, if any. Security definer so policies on
-- household_members can use it without looking themselves up again.
create or replace function public.my_household() returns uuid
language sql stable security definer set search_path = ''
as $$ select household_id from public.household_members where user_id = auth.uid() $$;

create or replace function public.am_household_owner() returns boolean
language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.household_members where user_id = auth.uid() and role = 'owner') $$;

alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.household_items enable row level security;

create policy "see my household" on public.households for select using (id = public.my_household());
create policy "owner renames" on public.households for update using (id = public.my_household() and public.am_household_owner())
  with check (id = public.my_household());
create policy "see housemates" on public.household_members for select using (household_id = public.my_household());
create policy "rename myself" on public.household_members for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "shared items" on public.household_items for all using (household_id = public.my_household())
  with check (household_id = public.my_household());

grant select on public.households, public.household_members to authenticated;
grant update (name) on public.households to authenticated;
grant update (display_name) on public.household_members to authenticated;
grant select, insert, update, delete on public.household_items to authenticated;

create or replace function public.new_invite_code() returns text
language sql volatile set search_path = ''
as $$ select upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)) $$;

create or replace function public.create_household(p_name text, p_display_name text) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  hid uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if exists (select 1 from public.household_members where user_id = auth.uid()) then
    raise exception 'You are already in a household';
  end if;
  insert into public.households (name, invite_code, created_by)
  values (trim(p_name), public.new_invite_code(), auth.uid()) returning id into hid;
  insert into public.household_members (household_id, user_id, display_name, role)
  values (hid, auth.uid(), trim(p_display_name), 'owner');
  return hid;
end;
$$;

create or replace function public.join_household(p_code text, p_display_name text) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  hid uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if exists (select 1 from public.household_members where user_id = auth.uid()) then
    raise exception 'You are already in a household';
  end if;
  select id into hid from public.households where invite_code = upper(trim(p_code));
  if hid is null then raise exception 'No household has that code'; end if;
  if (select count(*) from public.household_members where household_id = hid) >= 12 then
    raise exception 'That household is full';
  end if;
  insert into public.household_members (household_id, user_id, display_name)
  values (hid, auth.uid(), trim(p_display_name));
  return hid;
end;
$$;

-- Whenever someone leaves (or deletes their account), the last person out
-- deletes the household and its lists, and if the owner left, the
-- longest-standing member becomes the owner.
create or replace function public.household_member_gone() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.household_members where household_id = old.household_id) then
    delete from public.households where id = old.household_id;
  elsif not exists (select 1 from public.household_members where household_id = old.household_id and role = 'owner') then
    update public.household_members set role = 'owner'
    where household_id = old.household_id and user_id = (
      select user_id from public.household_members where household_id = old.household_id order by joined_at limit 1
    );
  end if;
  return null;
end;
$$;
create trigger household_member_gone after delete on public.household_members
  for each row execute function public.household_member_gone();

create or replace function public.leave_household() returns void
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.household_members where user_id = auth.uid();
end;
$$;

create or replace function public.remove_household_member(p_user uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.am_household_owner() then raise exception 'Only the owner can remove people'; end if;
  if p_user = auth.uid() then raise exception 'Use leave instead'; end if;
  delete from public.household_members where user_id = p_user and household_id = public.my_household();
end;
$$;

create or replace function public.reset_household_code() returns text
language plpgsql security definer set search_path = ''
as $$
declare
  code text := public.new_invite_code();
begin
  if not public.am_household_owner() then raise exception 'Only the owner can change the code'; end if;
  update public.households set invite_code = code where id = public.my_household();
  return code;
end;
$$;

revoke all on function public.household_member_gone(), public.my_household(), public.am_household_owner(), public.new_invite_code(),
  public.create_household(text, text), public.join_household(text, text), public.leave_household(),
  public.remove_household_member(uuid), public.reset_household_code() from public;
grant execute on function public.my_household(), public.am_household_owner(),
  public.create_household(text, text), public.join_household(text, text), public.leave_household(),
  public.remove_household_member(uuid), public.reset_household_code() to authenticated;
