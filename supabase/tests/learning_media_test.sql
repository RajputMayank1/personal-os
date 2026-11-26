-- Books, reading logs, courses, skills, practice and media.
reset role;
delete from auth.users;
insert into auth.users (id, email) values
  ('99999999-9999-9999-9999-999999999999', 'lm@example.com'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'lm2@example.com');

set role authenticated;
select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999999', false);
do $$
declare
  b uuid;
  s uuid;
begin
  insert into public.books (title, total_pages, current_page) values ('Atomic Habits', 320, 40) returning id into b;
  insert into public.reading_logs (book_id, log_date, pages) values (b, current_date, 40);
  insert into public.courses (title, total_lessons, done_lessons) values ('SQL', 10, 3);
  insert into public.skills (name, level) values ('Guitar', 3) returning id into s;
  insert into public.skill_practice (skill_id, practiced_on, minutes) values (s, current_date, 30);
  insert into public.media_items (kind, title, status, rating) values ('show', 'Panchayat', 'done', 5);
  begin
    update public.books set current_page = 400 where id = b;
    assert false, 'page past the end accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.skills (name, level) values ('Over', 11);
    assert false, 'level 11 accepted';
  exception when check_violation then null;
  end;
  begin
    insert into public.media_items (kind, title) values ('book', 'X');
    assert false, 'unknown media kind accepted';
  exception when check_violation then null;
  end;
  perform set_config('test.book', b::text, false);
  perform set_config('test.skill', s::text, false);
end $$;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', false);
do $$
begin
  assert (select count(*) from public.books) = 0, 'B sees A books';
  assert (select count(*) from public.reading_logs) = 0, 'B sees A reading';
  assert (select count(*) from public.courses) = 0, 'B sees A courses';
  assert (select count(*) from public.skills) = 0, 'B sees A skills';
  assert (select count(*) from public.media_items) = 0, 'B sees A media';
  begin
    insert into public.reading_logs (book_id, log_date, pages) values (current_setting('test.book')::uuid, current_date, 5);
    assert false, 'B logged reading on A book';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.skill_practice (skill_id, practiced_on, minutes) values (current_setting('test.skill')::uuid, current_date, 5);
    assert false, 'B logged practice on A skill';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
