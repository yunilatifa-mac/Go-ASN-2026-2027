-- GO ASN 2026 – BAGIAN 2 dari 3: keamanan, aturan Kepmen 674/2026, penyimpanan gambar
-- Supabase > SQL Editor > New query (kosong) > tempel SELURUH isi file ini > Run.
begin;

-- =====================================================================
-- GO ASN 2026 – Migrasi 3: Row Level Security + konfigurasi resmi
-- =====================================================================

-- ---------- Hak dasar tabel ----------
revoke all on all tables in schema public from anon;
grant select, insert, update, delete on all tables in schema public to authenticated;

alter table public.profiles               enable row level security;
alter table public.user_roles             enable row level security;
alter table public.teachers               enable row level security;
alter table public.students               enable row level security;
alter table public.access_codes           enable row level security;
alter table public.exam_categories        enable row level security;
alter table public.exam_packages          enable row level security;
alter table public.question_banks         enable row level security;
alter table public.questions              enable row level security;
alter table public.answer_options         enable row level security;
alter table public.exam_sessions          enable row level security;
alter table public.student_answers        enable row level security;
alter table public.exam_results           enable row level security;
alter table public.score_settings         enable row level security;
alter table public.exam_rules             enable row level security;
alter table public.passing_grade_settings enable row level security;
alter table public.leaderboard            enable row level security;
alter table public.explanations           enable row level security;
alter table public.package_questions      enable row level security;

-- ---------- Super admin: akses penuh ----------
do $$
declare t text;
begin
  foreach t in array array[
    'profiles','user_roles','teachers','students','access_codes','exam_categories','exam_packages',
    'question_banks','questions','answer_options','explanations','package_questions',
    'score_settings','exam_rules','passing_grade_settings'
  ] loop
    execute format('create policy admin_all on public.%I for all to authenticated using (public.is_super_admin()) with check (public.is_super_admin())', t);
  end loop;
  -- data hasil ujian hanya ditulis oleh fungsi penilaian; admin boleh membaca & menghapus
  foreach t in array array['exam_sessions','student_answers','exam_results','leaderboard'] loop
    execute format('create policy admin_read on public.%I for select to authenticated using (public.is_super_admin())', t);
    execute format('create policy admin_delete on public.%I for delete to authenticated using (public.is_super_admin())', t);
  end loop;
end $$;

-- ---------- Profil & peran ----------
create policy own_profile_read on public.profiles for select to authenticated
  using (id = auth.uid());
create policy teacher_reads_student_profiles on public.profiles for select to authenticated
  using (exists (select 1 from public.students s where s.user_id = profiles.id and public.teacher_has_student(s.id)));
create policy own_role_read on public.user_roles for select to authenticated
  using (user_id = auth.uid());

-- ---------- Guru & peserta ----------
create policy teacher_self on public.teachers for select to authenticated
  using (user_id = auth.uid());
create policy student_self on public.students for select to authenticated
  using (id = public.current_student_id());
create policy teacher_students on public.students for select to authenticated
  using (teacher_id is not null and teacher_id = public.current_teacher_id());

-- ---------- Referensi yang boleh dibaca semua pengguna aktif ----------
create policy active_read on public.exam_categories for select to authenticated
  using (public.current_app_role() is not null);
create policy active_read on public.score_settings for select to authenticated
  using (public.current_app_role() is not null);
create policy active_read on public.exam_rules for select to authenticated
  using (public.current_app_role() is not null);
create policy active_read on public.passing_grade_settings for select to authenticated
  using (public.current_app_role() is not null);
create policy published_read on public.exam_packages for select to authenticated
  using (is_published and public.current_app_role() is not null);
create policy teacher_reads_packages on public.exam_packages for select to authenticated
  using (public.current_app_role() = 'guru');

-- Soal, pilihan, kunci, pembahasan: TIDAK dapat dibaca langsung oleh peserta/guru.
-- Peserta memperoleh soal tanpa bobot melalui get_exam_session(), dan
-- kunci + pembahasan melalui get_result_review() setelah ujian selesai.

-- ---------- Sesi, jawaban, hasil ----------
create policy student_own on public.exam_sessions for select to authenticated
  using (student_id = public.current_student_id());
create policy teacher_students on public.exam_sessions for select to authenticated
  using (public.teacher_has_student(student_id));

create policy student_own on public.student_answers for select to authenticated
  using (exists (select 1 from public.exam_sessions s
                 where s.id = student_answers.session_id and s.student_id = public.current_student_id()));

create policy student_own on public.exam_results for select to authenticated
  using (student_id = public.current_student_id());
create policy teacher_students on public.exam_results for select to authenticated
  using (public.teacher_has_student(student_id));

create policy active_read on public.leaderboard for select to authenticated
  using (public.current_app_role() is not null);

-- =====================================================================
-- KONFIGURASI RESMI – KepmenPANRB Nomor 674 Tahun 2026
-- (dapat diubah hanya oleh super admin melalui menu Pengaturan)
-- =====================================================================
insert into public.score_settings
  (subtest, question_count, correct_weight, wrong_weight, blank_weight, min_option_weight, max_option_weight, max_score, regulation_ref) values ('TWK', 30, 5, 0, 0, 0, 5, 150, 'KepmenPANRB 674/2026 Lamp. I huruf F angka 3–5');
insert into public.score_settings
  (subtest, question_count, correct_weight, wrong_weight, blank_weight, min_option_weight, max_option_weight, max_score, regulation_ref) values ('TIU', 35, 5, 0, 0, 0, 5, 175, 'KepmenPANRB 674/2026 Lamp. I huruf F angka 3–5');
insert into public.score_settings
  (subtest, question_count, correct_weight, wrong_weight, blank_weight, min_option_weight, max_option_weight, max_score, regulation_ref) values ('TKP', 45, 5, 0, 0, 1, 5, 225, 'KepmenPANRB 674/2026 Lamp. I huruf F angka 3–5');
insert into public.score_settings
  (subtest, question_count, correct_weight, wrong_weight, blank_weight, min_option_weight, max_option_weight, max_score, regulation_ref) values ('SKB', null, 5, 0, 0, 0, 5, null, 'KepmenPANRB 674/2026 Lamp. I huruf G angka 4–5');

insert into public.exam_rules
  (exam_kind, duration_minutes, duration_netra_minutes, tpk_min_score, tpk_bonus_percent, regulation_ref) values ('SKD', 100, 130, null, null, 'KepmenPANRB 674/2026 Lamp. I huruf F angka 2');
insert into public.exam_rules
  (exam_kind, duration_minutes, duration_netra_minutes, tpk_min_score, tpk_bonus_percent, regulation_ref) values ('SKB', 90, 120, 120, 10, 'KepmenPANRB 674/2026 Lamp. I huruf G angka 3, 6, 7');

insert into public.passing_grade_settings
  (need_type, label, rule, twk_min, tiu_min, tkp_min, total_min, description, regulation_ref) values ('umum', 'Kebutuhan Umum', 'per_subtest', 65, 80, 166, null, 'Wajib memenuhi ketiga nilai minimal TWK, TIU, dan TKP.', 'KepmenPANRB 674/2026 Lamp. II huruf B');
insert into public.passing_grade_settings
  (need_type, label, rule, twk_min, tiu_min, tkp_min, total_min, description, regulation_ref) values ('cum_laude', 'Kebutuhan Khusus Cum Laude', 'total_and_tiu', null, 85, null, 311, 'Nilai kumulatif SKD minimal 311 dan TIU minimal 85.', 'KepmenPANRB 674/2026 Lamp. II huruf C angka 1');
insert into public.passing_grade_settings
  (need_type, label, rule, twk_min, tiu_min, tkp_min, total_min, description, regulation_ref) values ('diaspora', 'Kebutuhan Khusus Diaspora', 'total_and_tiu', null, 85, null, 311, 'Nilai kumulatif SKD minimal 311 dan TIU minimal 85.', 'KepmenPANRB 674/2026 Lamp. II huruf C angka 1');
insert into public.passing_grade_settings
  (need_type, label, rule, twk_min, tiu_min, tkp_min, total_min, description, regulation_ref) values ('disabilitas', 'Kebutuhan Khusus Penyandang Disabilitas', 'total_and_tiu', null, 60, null, 286, 'Nilai kumulatif SKD minimal 286 dan TIU minimal 60.', 'KepmenPANRB 674/2026 Lamp. II huruf C angka 2');
insert into public.passing_grade_settings
  (need_type, label, rule, twk_min, tiu_min, tkp_min, total_min, description, regulation_ref) values ('papua', 'Kebutuhan Khusus Putra/Putri Papua', 'total_and_tiu', null, 60, null, 286, 'Nilai kumulatif SKD minimal 286 dan TIU minimal 60.', 'KepmenPANRB 674/2026 Lamp. II huruf C angka 2');
insert into public.passing_grade_settings
  (need_type, label, rule, twk_min, tiu_min, tkp_min, total_min, description, regulation_ref) values ('olahragawan', 'Kebutuhan Khusus Olahragawan Berprestasi', 'lowest_applicant', null, null, null, null, 'Ambang batas mengikuti nilai terendah dari pelamar kebutuhan khusus olahragawan berprestasi, sehingga status tidak dapat ditentukan dalam simulasi.', 'KepmenPANRB 674/2026 Lamp. II huruf C angka 3');

insert into public.exam_categories (code, name, exam_kind, description, sort_order) values ('SKD', 'SKD CPNS', 'SKD', 'Seleksi Kompetensi Dasar: TWK, TIU, TKP', 1);
insert into public.exam_categories (code, name, exam_kind, description, sort_order) values ('SKB_GURU', 'SKB Guru', 'SKB', 'Materi disusun instansi pembina JF Guru', 2);
insert into public.exam_categories (code, name, exam_kind, description, sort_order) values ('SKB_NAKES', 'SKB Tenaga Kesehatan', 'SKB', 'Materi disusun instansi pembina JF kesehatan', 3);
insert into public.exam_categories (code, name, exam_kind, description, sort_order) values ('SKB_TEKNIS', 'SKB Tenaga Teknis', 'SKB', 'Materi disusun instansi pembina JF teknis', 4);
insert into public.exam_categories (code, name, exam_kind, description, sort_order) values ('SKB_PELAKSANA', 'SKB Jabatan Pelaksana', 'SKB', 'Disusun instansi teknis atau soal JF satu rumpun', 5);
insert into public.exam_categories (code, name, exam_kind, description, sort_order) values ('SKB_LAINNYA', 'SKB Formasi Lainnya', 'SKB', 'Formasi lain sesuai kebutuhan instansi', 6);


-- =====================================================================
-- GO ASN 2026 – Migrasi 4: penyimpanan gambar soal (Supabase Storage)
-- =====================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('question-images', 'question-images', true, 5242880,
        array['image/png', 'image/jpeg', 'image/webp', 'image/svg+xml', 'image/gif'])
on conflict (id) do nothing;

create policy "Gambar soal dapat dibaca publik"
  on storage.objects for select
  using (bucket_id = 'question-images');

create policy "Super admin mengunggah gambar soal"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'question-images' and public.is_super_admin());

create policy "Super admin mengubah gambar soal"
  on storage.objects for update to authenticated
  using (bucket_id = 'question-images' and public.is_super_admin());

create policy "Super admin menghapus gambar soal"
  on storage.objects for delete to authenticated
  using (bucket_id = 'question-images' and public.is_super_admin());

-- Opsional: tutup otomatis sesi yang waktunya habis setiap menit (aktifkan ekstensi pg_cron dulu).
-- select cron.schedule('goasn-finalize-expired', '* * * * *', $$select public.finalize_expired_sessions()$$);

-- =====================================================================
-- GO ASN 2026 – Migrasi 5: kode akses bersama (peserta mendaftar sendiri)
-- Satu kode dipakai banyak peserta. Peserta mengetik nama + kode bersama;
-- bila namanya belum terdaftar pada kode itu, akun dibuat otomatis oleh
-- edge function participant-login.
-- =====================================================================

create table if not exists public.registration_codes (
  id           uuid primary key default gen_random_uuid(),
  code         text not null unique check (code ~ '^[A-Z0-9]{6,20}$'),
  label        text not null default 'Kode bersama',
  teacher_id   uuid references public.teachers (id) on delete set null,
  study_group  text,
  is_active    boolean not null default true,
  expires_at   timestamptz,
  max_uses     int check (max_uses is null or max_uses > 0),
  used_count   int not null default 0,
  created_by   uuid references auth.users (id) on delete set null,
  created_at   timestamptz not null default now()
);

alter table public.students
  add column if not exists registration_code_id uuid references public.registration_codes (id) on delete set null;
create index if not exists students_regcode_idx on public.students (registration_code_id);

alter table public.registration_codes enable row level security;
grant select, insert, update, delete on public.registration_codes to authenticated;
drop policy if exists admin_all on public.registration_codes;
create policy admin_all on public.registration_codes for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());

-- Dipakai edge function (service role): cari kode bersama yang masih berlaku.
create or replace function public.shared_code_lookup(p_code text) returns public.registration_codes
language sql stable security definer set search_path = public as $$
  select * from public.registration_codes
  where code = upper(trim(p_code))
    and is_active
    and (expires_at is null or expires_at > now())
$$;

-- Dipakai edge function (service role): cari peserta dengan nama sama pada kode bersama itu.
create or replace function public.shared_code_find_student(p_code_id uuid, p_full_name text)
returns table (student_id uuid, user_id uuid, email text, personal_code_active boolean)
language sql stable security definer set search_path = public as $$
  select s.id, s.user_id, u.email,
         coalesce((select c.is_active from public.access_codes c where c.student_id = s.id), false)
  from public.students s
  join public.profiles p on p.id = s.user_id
  join auth.users u on u.id = s.user_id
  where s.registration_code_id = p_code_id
    and public.normalize_name(p.full_name) = public.normalize_name(p_full_name)
  order by s.created_at
  limit 1
$$;

-- Tambah hitungan pemakaian secara aman (menolak bila kuota habis).
create or replace function public.shared_code_claim(p_code_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update public.registration_codes
     set used_count = used_count + 1
   where id = p_code_id and (max_uses is null or used_count < max_uses)
  returning used_count into n;
  return n is not null;
end $$;

revoke execute on function public.shared_code_lookup(text), public.shared_code_find_student(uuid, text),
  public.shared_code_claim(uuid) from public, anon, authenticated;
grant execute on function public.shared_code_lookup(text), public.shared_code_find_student(uuid, text),
  public.shared_code_claim(uuid) to service_role;

-- =====================================================================
-- GO ASN 2026 – Migrasi 6: izin service role
-- Proyek Supabase baru tidak lagi otomatis memberi izin tabel ke service_role.
-- Edge function admin-users dan participant-login membutuhkannya.
-- =====================================================================
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;
alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;
alter default privileges in schema public grant execute on functions to service_role;


commit;
-- Selesai: 2_keamanan.sql
