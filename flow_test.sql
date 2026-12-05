-- Uji alur ujian end-to-end di Postgres lokal (dengan auth tiruan)
\set ON_ERROR_STOP 1
\pset pager off

-- ---- data uji (sebagai pemilik DB) ----
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin@uji.id'),
  ('00000000-0000-0000-0000-0000000000b1', 'guru1@uji.id'),
  ('00000000-0000-0000-0000-0000000000b2', 'guru2@uji.id'),
  ('00000000-0000-0000-0000-0000000000c1', 'p-1@peserta.goasn.local'),
  ('00000000-0000-0000-0000-0000000000c2', 'p-2@peserta.goasn.local');
select public.make_super_admin('admin@uji.id', 'Admin Uji');
insert into public.profiles (id, full_name) values
  ('00000000-0000-0000-0000-0000000000b1', 'Guru Satu'), ('00000000-0000-0000-0000-0000000000b2', 'Guru Dua'),
  ('00000000-0000-0000-0000-0000000000c1', 'Siti  Rahmawati'), ('00000000-0000-0000-0000-0000000000c2', 'Budi Santoso');
insert into public.user_roles values
  ('00000000-0000-0000-0000-0000000000b1', 'guru'), ('00000000-0000-0000-0000-0000000000b2', 'guru'),
  ('00000000-0000-0000-0000-0000000000c1', 'peserta'), ('00000000-0000-0000-0000-0000000000c2', 'peserta');
insert into public.teachers (id, user_id) values
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b1'),
  ('10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000b2');
insert into public.students (id, user_id, teacher_id, study_group, is_kdkmp_knmp, tpk_score) values
  ('20000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000c1', '10000000-0000-0000-0000-000000000001', 'Kelas A', true, 125),
  ('20000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000c2', '10000000-0000-0000-0000-000000000002', 'Kelas B', false, null);
insert into public.access_codes (code, student_id) values ('SITI2026AB', '20000000-0000-0000-0000-000000000001'), ('BUDI2026CD', '20000000-0000-0000-0000-000000000002');

create or replace function pg_temp.as_user(p uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(p::text, ''), false); end $$;

-- ---- 1. login peserta (anon) ----
set role anon;
select 'login cocok' as uji, public.participant_login_email('siti rahmawati', ' siti2026ab ') as email;
select 'login nama salah' as uji, public.participant_login_email('Siti R', 'SITI2026AB') is null as hasil_null;
do $$ begin
  begin perform count(*) from public.questions; raise exception 'GAGAL: anon bisa membaca soal';
  exception when insufficient_privilege then raise notice 'OK: anon tidak bisa membaca tabel soal'; end;
end $$;
reset role;

-- ---- 2. peserta mengerjakan simulasi SKD, menjawab semua dengan kunci/bobot tertinggi ----
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
set role authenticated;
select 'peran' as uji, public.current_app_role();
select 'peserta baca kunci langsung' as uji, count(*) as baris_terlihat from public.answer_options;
select 'peserta baca pembahasan' as uji, count(*) as baris_terlihat from public.explanations;
select 'paket tersedia' as uji, jsonb_array_length(public.list_student_packages()) as jumlah;

create temp table t_sess as
  select public.start_exam((select id from public.exam_packages where title like 'Simulasi SKD%')) as sid;
select 'sesi sama saat dilanjutkan' as uji,
  public.start_exam((select id from public.exam_packages where title like 'Simulasi SKD%')) = (select sid from t_sess) as sama;

create temp table t_data as select public.get_exam_session((select sid from t_sess)) as d;
select 'jumlah soal sesi' as uji, jsonb_array_length(d -> 'questions') from t_data;
select 'bobot bocor ke peserta?' as uji, (d::text like '%"weight"%') as bocor from t_data;
select 'urutan subtes' as uji, string_agg(distinct (q ->> 'number')::int / 1000 || '', ','),
  (select array_agg(x ->> 'subtest' order by (x ->> 'number')::int) from t_data, jsonb_array_elements(d -> 'questions') x)[1:1] as pertama,
  (select array_agg(x ->> 'subtest' order by (x ->> 'number')::int) from t_data, jsonb_array_elements(d -> 'questions') x)[110:110] as terakhir
from t_data, jsonb_array_elements(d -> 'questions') q;
reset role;

-- siapkan jawaban terbaik (dihitung sebagai pemilik DB, lalu dikirim sebagai peserta)
create temp table t_ans as
  select jsonb_agg(jsonb_build_object('question_id', q.id, 'option_id',
          (select o.id from public.answer_options o where o.question_id = q.id order by o.weight desc limit 1),
          'is_doubtful', false)) as a
  from public.questions q;
-- kosongkan 2 soal TWK, salahkan 1 soal TIU, dan pilih bobot 4 pada 1 soal TKP
create temp table t_ans2 as
  select jsonb_agg(e) as a from (
    select case
      when q.code = 'TIU-0001' then jsonb_build_object('question_id', q.id, 'option_id',
            (select o.id from public.answer_options o where o.question_id = q.id and o.weight = 0 limit 1), 'is_doubtful', true)
      when q.code = 'TKP-0001' then jsonb_build_object('question_id', q.id, 'option_id',
            (select o.id from public.answer_options o where o.question_id = q.id and o.weight = 4), 'is_doubtful', false)
      else jsonb_build_object('question_id', q.id, 'option_id',
            (select o.id from public.answer_options o where o.question_id = q.id order by o.weight desc limit 1), 'is_doubtful', false)
    end as e
    from public.questions q where q.code not in ('TWK-0001', 'TWK-0002')) x;
grant select on t_ans2, t_sess to authenticated;

set role authenticated;
select 'simpan jawaban' as uji, public.save_answers((select sid from t_sess), (select a from t_ans2));
-- ubah jawaban lalu kembalikan (peserta bisa mengubah)
select 'hapus jawaban' as uji, public.save_answers((select sid from t_sess),
  jsonb_build_array(jsonb_build_object('question_id', (select x ->> 'id' from t_data, jsonb_array_elements(d -> 'questions') x where x ->> 'subtest' = 'TKP' limit 1), 'option_id', null, 'is_doubtful', false)));
select 'jawaban tersimpan' as uji, count(*) from public.student_answers;
create temp table t_res as select public.finish_exam((select sid from t_sess)) as rid;
select 'hasil' as uji, score_twk, score_tiu, score_tkp, total_score, max_score, answered_count, blank_count, passed
  from public.exam_results;
select 'detail ambang batas' as uji, pass_detail -> 'items' from public.exam_results;
select 'kompetensi' as uji, jsonb_array_length(competency) from public.exam_results;
select 'review tersedia' as uji, jsonb_array_length(public.get_result_review((select rid from t_res)) -> 'review') as soal;
select 'simpan setelah selesai ditolak?' as uji;
do $$ begin
  begin perform public.save_answers((select sid from t_sess), '[]'::jsonb); raise exception 'GAGAL: masih bisa menyimpan';
  exception when others then raise notice 'OK: %', sqlerrm; end;
end $$;
do $$ begin
  begin insert into public.exam_results (session_id, student_id, package_id, exam_kind, mode, need_type, total_score, max_score, question_count, answered_count, blank_count)
        select session_id, student_id, package_id, exam_kind, mode, need_type, 550, 550, 110, 110, 0 from public.exam_results limit 1;
        raise exception 'GAGAL: peserta bisa menulis nilai';
  exception when others then raise notice 'OK manipulasi nilai ditolak: %', sqlerrm; end;
end $$;
select 'leaderboard' as uji, rank, full_name, best_total, is_me from public.get_leaderboard();
reset role;

-- ---- 3. guru: hanya peserta bimbingannya ----
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
set role authenticated;
select 'guru1 lihat peserta' as uji, count(*) from public.students;
select 'guru1 lihat hasil' as uji, count(*) from public.exam_results;
select 'guru1 lihat soal' as uji, count(*) from public.questions;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
set role authenticated;
select 'guru2 lihat hasil peserta guru1' as uji, count(*) from public.exam_results;
do $$ begin
  begin perform public.get_result_review((select id from public.exam_results limit 1));
    raise notice 'guru2 review: tidak ada hasil terlihat';
  exception when others then raise notice 'OK guru2 ditolak: %', sqlerrm; end;
end $$;
reset role;

-- ---- 4. kode akses dinonaktifkan ----
update public.access_codes set is_active = false where code = 'BUDI2026CD';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c2');
set role authenticated;
select 'peran budi nonaktif' as uji, public.current_app_role();
do $$ begin
  begin perform public.start_exam((select id from public.exam_packages limit 1)); raise exception 'GAGAL';
  exception when others then raise notice 'OK nonaktif ditolak: %', sqlerrm; end;
end $$;
reset role;
update public.access_codes set is_active = true where code = 'BUDI2026CD';

-- ---- 5. ambang batas kategori khusus ----
select 'cum laude 300/TIU90' as uji, public.evaluate_passing('cum_laude', 100, 90, 110) -> 'passed';
select 'cum laude 311/TIU85' as uji, public.evaluate_passing('cum_laude', 61, 85, 165) -> 'passed';
select 'disabilitas 286/TIU60' as uji, public.evaluate_passing('disabilitas', 60, 60, 166) -> 'passed';
select 'disabilitas TIU55' as uji, public.evaluate_passing('disabilitas', 80, 55, 200) -> 'passed';
select 'umum TKP165' as uji, public.evaluate_passing('umum', 150, 175, 165) -> 'passed';
select 'olahragawan' as uji, public.evaluate_passing('olahragawan', 150, 175, 225) -> 'passed';

-- ---- 6. SKB 80 soal + bonus TPK, dan durasi netra ----
insert into public.question_banks (id, name, exam_kind) values ('30000000-0000-0000-0000-000000000001', 'Bank SKB uji', 'SKB');
insert into public.questions (id, code, bank_id, subtest, materi, submateri, question_text)
  select gen_random_uuid(), 'SKB-T' || lpad(g::text, 3, '0'), '30000000-0000-0000-0000-000000000001', 'SKB', 'Teknis', 'Umum', 'Soal SKB ' || g
  from generate_series(1, 80) g;
insert into public.answer_options (question_id, label, option_text, weight)
  select q.id, l, 'Opsi ' || l, case when l = 'A' then 5 else 0 end
  from public.questions q cross join unnest(array['A','B','C','D']) l where q.subtest = 'SKB';
insert into public.exam_packages (id, title, exam_kind, mode, need_type, duration_minutes, duration_netra_minutes, skb_question_count, apply_tpk_bonus)
  values ('40000000-0000-0000-0000-000000000001', 'SKB KDKMP uji', 'SKB', 'simulasi', 'disabilitas', 90, 120, 80, true);
insert into public.package_questions (package_id, question_id, position)
  select '40000000-0000-0000-0000-000000000001', id, row_number() over (order by code) from public.questions where subtest = 'SKB' and code <= 'SKB-T079';
do $$ begin
  begin update public.exam_packages set is_published = true where id = '40000000-0000-0000-0000-000000000001'; raise exception 'GAGAL: 79 soal bisa terbit';
  exception when others then raise notice 'OK terbit ditolak: %', sqlerrm; end;
end $$;
insert into public.package_questions (package_id, question_id, position)
  select '40000000-0000-0000-0000-000000000001', id, 80 from public.questions where code = 'SKB-T080';
update public.exam_packages set is_published = true where id = '40000000-0000-0000-0000-000000000001';
update public.students set is_netra = true where id = '20000000-0000-0000-0000-000000000001';

select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
set role authenticated;
create temp table t_skb as select public.start_exam('40000000-0000-0000-0000-000000000001') as sid;
select 'durasi SKB netra (kebutuhan disabilitas)' as uji, duration_minutes from public.exam_sessions where id = (select sid from t_skb);
reset role;
-- jawab 76 benar (380) -> +40 bonus, dibatasi maksimal 400
create temp table t_skb_ans as select jsonb_agg(jsonb_build_object('question_id', q.id, 'option_id',
   (select o.id from public.answer_options o where o.question_id = q.id and o.label = case when q.code <= 'SKB-T076' then 'A' else 'B' end))) a
   from public.questions q where q.subtest = 'SKB';
grant select on t_skb_ans, t_skb to authenticated;
set role authenticated;
select public.save_answers((select sid from t_skb), (select a from t_skb_ans)) is not null as tersimpan;
select public.finish_exam((select sid from t_skb)) is not null as selesai;
select 'SKB' as uji, score_skb_raw, score_skb_bonus, total_score, max_score from public.exam_results where exam_kind = 'SKB';
reset role;

-- ---- 7. waktu habis -> otomatis selesai ----
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c2');
set role authenticated;
create temp table t_exp as select public.start_exam((select id from public.exam_packages where title like 'Latihan TWK%')) as sid;
reset role;
update public.exam_sessions set deadline_at = now() - interval '5 minutes' where id = (select sid from t_exp);
grant select on t_exp to authenticated;
set role authenticated;
select 'sesi kedaluwarsa dimuat' as uji, (public.get_exam_session((select sid from t_exp)) -> 'session' ->> 'status') as status;
select 'latihan tidak dinilai ambang batas' as uji, passed, mode from public.exam_results where student_id = public.current_student_id();
reset role;

select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
set role authenticated;
select 'statistik admin' as uji, public.admin_dashboard_stats() - 'recent';
reset role;
