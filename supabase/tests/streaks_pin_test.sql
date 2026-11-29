-- Check-in freezes, the higher habit freeze backstop, barcode meals and the privacy PIN.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('31313131-3131-3131-3131-313131313131', 'sp@example.com'),
  ('32323232-3232-3232-3232-323232323232', 'sp2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '31313131-3131-3131-3131-313131313131', false);
select set_config('request.jwt.claims', '{}', false);

do $$
declare h uuid; m date := date_trunc('month', current_date - 40)::date; r jsonb; -- a past month, so every day in it is loggable
begin
  -- Barcode meals are allowed.
  insert into public.meals (eaten_on, meal, description, source) values (current_date, 'snack', 'Oat bar', 'barcode');

  -- Five habit freezes a month now pass the backstop; the sixth doesn't.
  insert into public.habits (name, days, start_date) values ('Walk', 127, m) returning id into h;
  for i in 0..4 loop
    insert into public.habit_logs (habit_id, log_date, status) values (h, m + i, 'freeze');
  end loop;
  begin
    insert into public.habit_logs (habit_id, log_date, status) values (h, m + 5, 'freeze');
    assert false, 'sixth habit freeze accepted';
  exception when raise_exception then null;
  end;

  -- Check-in freezes: three a month, past days only, one per day.
  insert into public.checkin_freezes (freeze_date) values (m);
  begin
    insert into public.checkin_freezes (freeze_date) values (m);
    assert false, 'same day twice';
  exception when unique_violation then null;
  end;
  insert into public.checkin_freezes (freeze_date) values (m + 1), (m + 2);
  begin
    insert into public.checkin_freezes (freeze_date) values (m + 3);
    assert false, 'fourth check-in freeze accepted';
  exception when raise_exception then null;
  end;
  begin
    insert into public.checkin_freezes (freeze_date) values (current_date + 10);
    assert false, 'future freeze accepted';
  exception when raise_exception then null;
  end;

  -- PIN: off until set; set needs 4-8 digits.
  assert (public.privacy_pin_status() ->> 'enabled')::boolean = false, 'pin on before set';
  begin
    perform public.set_privacy_pin('12a4');
    assert false, 'bad pin accepted';
  exception when raise_exception then null;
  end;
  assert public.set_privacy_pin('2468', null, 5), 'set failed';
  r := public.privacy_pin_status();
  assert (r ->> 'enabled')::boolean and (r ->> 'length')::int = 4 and (r ->> 'lock_minutes')::int = 5, 'status wrong';
  assert (public.verify_privacy_pin('2468') ->> 'ok')::boolean, 'right pin refused';
  perform public.set_privacy_lock_minutes(15);
  assert (public.privacy_pin_status() ->> 'lock_minutes')::int = 15, 'lock minutes not saved';
  begin
    perform public.set_privacy_lock_minutes(1000);
    assert false, 'silly lock delay accepted';
  exception when check_violation then null;
  end;
  assert not (public.verify_privacy_pin('1111') ->> 'ok')::boolean, 'wrong pin accepted';
  -- Changing it needs the current PIN.
  assert not public.set_privacy_pin('1357', '0000'), 'changed with wrong pin';
  assert public.set_privacy_pin('1357', '2468'), 'change failed';
  assert (public.verify_privacy_pin('1357') ->> 'ok')::boolean, 'new pin refused';
  -- Five wrong tries in a row lock it, even with the right PIN.
  for i in 1..5 loop perform public.verify_privacy_pin('0000'); end loop;
  r := public.verify_privacy_pin('1357');
  assert not (r ->> 'ok')::boolean and (r ->> 'wait')::int > 0, 'not locked after 5 wrong';
  assert not public.remove_privacy_pin('1357'), 'removed while locked';
end $$;

-- The hash can't be read or changed directly.
do $$
begin
  begin
    perform * from public.privacy_pins;
    assert false, 'read pin table';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.privacy_pins;
    assert false, 'deleted pin row';
  exception when insufficient_privilege then null;
  end;
end $$;

-- Others see nothing of it.
select set_config('request.jwt.claim.sub', '32323232-3232-3232-3232-323232323232', false);
do $$
begin
  assert (public.privacy_pin_status() ->> 'enabled')::boolean = false, 'saw another user''s pin';
  assert (select count(*) from public.checkin_freezes) = 0, 'saw another user''s freezes';
end $$;

-- Forgot PIN: only a fresh sign-in turns it off.
select set_config('request.jwt.claim.sub', '31313131-3131-3131-3131-313131313131', false);
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method', 'password', 'timestamp', extract(epoch from now())::bigint - 3600)))::text, false);
do $$ begin assert not public.reset_privacy_pin_after_sign_in(), 'old sign-in reset the pin'; end $$;
select set_config('request.jwt.claims', json_build_object('amr', json_build_array(json_build_object('method', 'password', 'timestamp', extract(epoch from now())::bigint - 60)))::text, false);
do $$
begin
  assert public.reset_privacy_pin_after_sign_in(), 'fresh sign-in did not reset';
  assert (public.privacy_pin_status() ->> 'enabled')::boolean = false, 'pin still on';
end $$;
reset role;
