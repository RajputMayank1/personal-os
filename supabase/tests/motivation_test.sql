-- Motivation settings and the weekly batch (server only).
reset role;
delete from auth.users;
insert into auth.users (id, email) values ('99999999-9999-9999-9999-999999999999', 'm@example.com');
insert into public.motivation_batches (week_start, messages, source)
values ('2026-11-30', '[{"title":"Small steps count","body":"One small thing done well is enough."}]', 'library');

do $$
begin
  begin
    insert into public.motivation_batches (week_start, messages, source) values ('2026-12-07', '{"title":"x"}', 'ai');
    assert false, 'a batch that is not a list accepted';
  exception when check_violation then null;
  end;
end $$;

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
begin
  assert (select motivation_time from public.user_settings) = '08:00', 'morning motivation should be on by default';
  assert (select motivation2_time from public.user_settings) is null, 'second motivation should be off by default';
  assert (select smart_notifications from public.user_settings), 'smart messages should be on by default';
  update public.user_settings set motivation_time = null, motivation2_time = '14:00', smart_notifications = false;
  assert (select motivation2_time from public.user_settings) = '14:00', 'second time not saved';

  -- Supabase grants table access by default and RLS (no policies) hides every row;
  -- plain Postgres refuses outright. Either way, users can't read it.
  begin
    assert (select count(*) from public.motivation_batches) = 0, 'users can read the batch table';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.motivation_batches (week_start, messages, source) values ('2026-12-14', '[]', 'ai');
    assert false, 'users can write the batch table';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;
delete from auth.users;
delete from public.motivation_batches;
