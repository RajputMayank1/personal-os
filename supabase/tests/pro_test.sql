-- Pro subscriptions: read-only to users, one free trial each.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'pa@example.com'),
  ('22222222-2222-2222-2222-222222222222', 'pb@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
do $$
begin
  -- Can't grant yourself Pro.
  begin
    insert into public.subscriptions (user_id, provider, status, pro_until)
    values (auth.uid(), 'manual', 'active', now() + interval '1 year');
    assert false, 'inserted own subscription';
  exception when insufficient_privilege then null;
  end;
  perform public.start_pro_trial();
  assert (select pro_until > now() + interval '6 days' from public.subscriptions), 'trial not granted';
  begin
    update public.subscriptions set pro_until = now() + interval '10 years';
    assert false, 'extended own subscription';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.start_pro_trial();
    assert false, 'second trial';
  exception when raise_exception then null;
  end;
end $$;

-- Others can't see it.
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  assert (select count(*) from public.subscriptions) = 0, 'saw another user''s subscription';
end $$;

-- A trial used up after it expired still can't be restarted.
reset role;
update public.subscriptions set pro_until = now() - interval '1 day';
set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
do $$
begin
  begin
    perform public.start_pro_trial();
    assert false, 'trial restarted';
  exception when raise_exception then null;
  end;
end $$;
reset role;
