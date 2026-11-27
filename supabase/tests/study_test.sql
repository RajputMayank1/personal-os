-- Exams, subjects, chapters and study sessions.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 's@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 's2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
declare
  ex uuid;
  sub uuid;
  ch uuid;
begin
  ex := public.create_exam('JEE Main 2027', 'jee', '2027-01-22',
    '[{"name":"Physics","chapters":["Kinematics","Optics"]},{"name":"Maths","chapters":["Vectors"]}]'::jsonb);
  assert (select count(*) from public.exam_subjects where exam_id = ex) = 2, 'two subjects';
  assert (select count(*) from public.exam_chapters where exam_id = ex) = 3, 'three chapters';
  assert (select string_agg(name, ',' order by sort_order) from public.exam_chapters c where c.subject_id = (select id from public.exam_subjects where name = 'Physics')) = 'Kinematics,Optics', 'chapter order';
  begin
    perform public.create_exam('Empty', null, null, '[]'::jsonb);
    assert false, 'exam with no subjects accepted';
  exception when invalid_parameter_value then null;
  end;
  select id into sub from public.exam_subjects where exam_id = ex and name = 'Physics';
  select id into ch from public.exam_chapters where subject_id = sub limit 1;
  begin
    update public.exam_chapters set stage = 4 where id = ch;
    assert false, 'stage 4 accepted';
  exception when check_violation then null;
  end;

  insert into public.study_sessions (planned_min, work_min, break_min, exam_id, subject_id, chapter_id) values (120, 50, 10, ex, sub, ch);
  begin
    insert into public.study_sessions (planned_min) values (60);
    assert false, 'two running sessions accepted';
  exception when unique_violation then null;
  end;
  begin
    update public.study_sessions set status = 'done' where ended_at is null;
    assert false, 'done without an end time accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.study_sessions (planned_min, work_min, ended_at, status) values (60, 25, now(), 'done');
    assert false, 'work without break accepted';
  exception when check_violation then null;
  end;
  perform set_config('test.exam', ex::text, false);
  perform set_config('test.sub', sub::text, false);
  perform set_config('test.ch', ch::text, false);
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
declare
  mine uuid;
  mysub uuid;
begin
  assert (select count(*) from public.exams) = 0, 'B sees A exams';
  assert (select count(*) from public.exam_subjects) = 0, 'B sees A subjects';
  assert (select count(*) from public.exam_chapters) = 0, 'B sees A chapters';
  assert (select count(*) from public.study_sessions) = 0, 'B sees A sessions';
  begin
    insert into public.exam_subjects (exam_id, name) values (current_setting('test.exam')::uuid, 'Sneaky');
    assert false, 'B added a subject to A exam';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.study_sessions (planned_min, chapter_id) values (30, current_setting('test.ch')::uuid);
    assert false, 'B linked a session to A chapter';
  exception when insufficient_privilege then null;
  end;
  -- B's own exam, then try to put a chapter under A's subject.
  mine := public.create_exam('Boards', 'cbse12', null, '[{"name":"English","chapters":[]}]'::jsonb);
  select id into mysub from public.exam_subjects where exam_id = mine;
  begin
    insert into public.exam_chapters (exam_id, subject_id, name) values (mine, current_setting('test.sub')::uuid, 'Sneaky');
    assert false, 'B put a chapter under A subject';
  exception when insufficient_privilege then null;
  end;
  insert into public.exam_chapters (exam_id, subject_id, name) values (mine, mysub, 'The Last Lesson');
  -- A session for B can run while A has one running.
  insert into public.study_sessions (planned_min) values (25);
end $$;
reset role;
