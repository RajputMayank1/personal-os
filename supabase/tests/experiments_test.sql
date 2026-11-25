-- Experiments and their daily logs.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'x@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'x2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);

do $$
declare
  e uuid;
begin
  insert into public.experiments (title, metrics, start_date, days)
  values ('No caffeine after noon', array['sleep', 'mood'], current_date - 2, 14) returning id into e;
  insert into public.experiment_logs (experiment_id, log_date, kept) values (e, current_date - 2, true), (e, current_date, false);

  begin
    insert into public.experiment_logs (experiment_id, log_date, kept) values (e, current_date - 3, true);
    assert false, 'log before start accepted';
  exception when raise_exception then null;
  end;
  begin
    insert into public.experiment_logs (experiment_id, log_date, kept) values (e, current_date + 5, true);
    assert false, 'future log accepted';
  exception when raise_exception then null;
  end;
  begin
    insert into public.experiments (title, metrics, start_date, days) values ('Bad', array['coffee'], current_date, 14);
    assert false, 'unknown metric accepted';
  exception when check_violation then null;
  end;

  insert into public.experiments (title, metrics, start_date, days)
  values ('Two', array['mood'], current_date, 7), ('Three', array['mood'], current_date, 7), ('Four', array['mood'], current_date, 7), ('Five', array['mood'], current_date, 7);
  begin
    insert into public.experiments (title, metrics, start_date, days) values ('Six', array['mood'], current_date, 7);
    assert false, 'sixth running experiment accepted';
  exception when raise_exception then null;
  end;
  -- Stopping one frees a slot.
  update public.experiments set stopped_on = current_date where title = 'Two';
  insert into public.experiments (title, metrics, start_date, days) values ('Six', array['mood'], current_date, 7);

  update public.experiments set stopped_on = current_date - 1 where id = e;
  begin
    insert into public.experiment_logs (experiment_id, log_date, kept) values (e, current_date, true)
    on conflict (experiment_id, log_date) do update set kept = excluded.kept;
    assert false, 'log after stop accepted';
  exception when raise_exception then null;
  end;
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
declare
  other uuid;
begin
  assert (select count(*) from public.experiments) = 0, 'B sees A experiments';
  assert (select count(*) from public.experiment_logs) = 0, 'B sees A logs';
  reset role;
  select id into other from public.experiments where title = 'No caffeine after noon';
  set role authenticated;
  begin
    insert into public.experiment_logs (experiment_id, log_date, kept) values (other, current_date - 1, true);
    assert false, 'B logged on A experiment';
  exception when foreign_key_violation or insufficient_privilege then null;
  end;
end $$;
reset role;
