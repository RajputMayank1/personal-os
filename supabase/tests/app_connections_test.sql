-- Connected apps: users can see their own connection status but never the
-- tokens, and can't write connections or synced workouts themselves.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'ca@example.com'),
  ('22222222-2222-2222-2222-222222222222', 'cb@example.com');
insert into public.app_connections (user_id, provider, access_token, refresh_token)
values ('11111111-1111-1111-1111-111111111111', 'strava', 'secret-access', 'secret-refresh');
insert into public.synced_workouts (user_id, provider, external_id, done_on, kind)
values ('11111111-1111-1111-1111-111111111111', 'strava', '1', '2026-11-27', 'Run');
insert into public.synced_vitals (user_id, provider, reading_on, hrv_ms, resting_bpm)
values ('11111111-1111-1111-1111-111111111111', 'fitbit', '2026-11-27', 48.2, 58);

set role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
do $$
begin
  assert (select count(*) from (select provider, last_sync_at from public.app_connections) c) = 1, 'own connection not visible';
  assert (select count(*) from public.synced_workouts) = 1, 'own synced workout not visible';
  assert (select hrv_ms from public.synced_vitals) = 48.2, 'own heart reading not visible';
  begin
    insert into public.synced_vitals (user_id, provider, reading_on, resting_bpm) values (auth.uid(), 'fitbit', '2026-11-28', 60);
    assert false, 'inserted a heart reading';
  exception when insufficient_privilege then null;
  end;
  begin
    perform access_token from public.app_connections;
    assert false, 'read a token';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.app_connections (user_id, provider, access_token) values (auth.uid(), 'fitbit', 'x');
    assert false, 'inserted a connection';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.synced_workouts (user_id, provider, external_id, done_on, kind) values (auth.uid(), 'strava', '2', '2026-11-28', 'Run');
    assert false, 'inserted a synced workout';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);
do $$
begin
  assert (select count(*) from (select provider from public.app_connections) c) = 0, 'saw another user''s connection';
  assert (select count(*) from public.synced_workouts) = 0, 'saw another user''s workouts';
  assert (select count(*) from public.synced_vitals) = 0, 'saw another user''s heart readings';
end $$;

-- Deleting the account removes everything.
reset role;
delete from auth.users where id = '11111111-1111-1111-1111-111111111111';
do $$
begin
  assert (select count(*) from public.app_connections) = 0, 'connection outlived the account';
  assert (select count(*) from public.synced_workouts) = 0, 'workouts outlived the account';
  assert (select count(*) from public.synced_vitals) = 0, 'heart readings outlived the account';
end $$;
