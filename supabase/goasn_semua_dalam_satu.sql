-- GO ASN 2026 – SEMUA DALAM SATU FILE
begin;
-- Bersihkan sisa percobaan sebelumnya (aman untuk proyek baru).
drop policy if exists "Gambar soal dapat dibaca publik" on storage.objects;
drop policy if exists "Super admin mengunggah gambar soal" on storage.objects;
drop policy if exists "Super admin mengubah gambar soal" on storage.objects;
drop policy if exists "Super admin menghapus gambar soal" on storage.objects;
drop table if exists public.registration_codes cascade;
drop table if exists public.leaderboard cascade;
drop table if exists public.exam_results cascade;
drop table if exists public.student_answers cascade;
drop table if exists public.exam_sessions cascade;
drop table if exists public.package_questions cascade;
drop table if exists public.explanations cascade;
drop table if exists public.answer_options cascade;
drop table if exists public.questions cascade;
drop table if exists public.question_banks cascade;
drop table if exists public.exam_packages cascade;
drop table if exists public.exam_categories cascade;
drop table if exists public.access_codes cascade;
drop table if exists public.students cascade;
drop table if exists public.teachers cascade;
drop table if exists public.user_roles cascade;
drop table if exists public.profiles cascade;
drop table if exists public.score_settings cascade;
drop table if exists public.exam_rules cascade;
drop table if exists public.passing_grade_settings cascade;
drop function if exists public._finalize_session cascade;
drop function if exists public._guard_publish cascade;
drop function if exists public._package_problems cascade;
drop function if exists public.admin_dashboard_stats cascade;
drop function if exists public.current_app_role cascade;
drop function if exists public.current_student_id cascade;
drop function if exists public.current_teacher_id cascade;
drop function if exists public.evaluate_passing cascade;
drop function if exists public.finalize_expired_sessions cascade;
drop function if exists public.finish_exam cascade;
drop function if exists public.get_exam_session cascade;
drop function if exists public.get_leaderboard cascade;
drop function if exists public.get_my_account cascade;
drop function if exists public.get_result_review cascade;
drop function if exists public.is_super_admin cascade;
drop function if exists public.list_ranking_packages cascade;
drop function if exists public.list_student_packages cascade;
drop function if exists public.list_study_groups cascade;
drop function if exists public.make_super_admin cascade;
drop function if exists public.normalize_name cascade;
drop function if exists public.participant_login_email cascade;
drop function if exists public.save_answers cascade;
drop function if exists public.shared_code_claim cascade;
drop function if exists public.shared_code_find_student cascade;
drop function if exists public.shared_code_lookup cascade;
drop function if exists public.start_exam cascade;
drop function if exists public.teacher_has_student cascade;
drop function if exists public.touch_updated_at cascade;
drop function if exists public.validate_package cascade;
drop type if exists public.app_role cascade;
drop type if exists public.need_type cascade;
drop type if exists public.exam_kind cascade;
drop type if exists public.package_mode cascade;
drop type if exists public.subtest cascade;
drop type if exists public.difficulty cascade;
drop type if exists public.session_status cascade;
-- =====================================================================
-- GO ASN 2026 – Platform Simulasi CAT CPNS
-- Migrasi 1: skema tabel
-- Acuan: KepmenPANRB Nomor 674 Tahun 2026 (ditetapkan 20 November 2026)
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- Tipe enum ----------
create type public.app_role as enum ('super_admin', 'guru', 'peserta');
create type public.need_type as enum ('umum', 'cum_laude', 'diaspora', 'disabilitas', 'papua', 'olahragawan');
create type public.exam_kind as enum ('SKD', 'SKB');
create type public.package_mode as enum ('simulasi', 'latihan');
create type public.subtest as enum ('TWK', 'TIU', 'TKP', 'SKB');
create type public.difficulty as enum ('mudah', 'sedang', 'sulit');
create type public.session_status as enum ('berlangsung', 'selesai');

-- ---------- 1. profiles ----------
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   text not null check (length(trim(full_name)) between 3 and 120),
  email       text,
  phone       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- ---------- 2. user_roles (satu peran per akun) ----------
create table public.user_roles (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  role        public.app_role not null,
  created_at  timestamptz not null default now()
);

-- ---------- 3. teachers ----------
create table public.teachers (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null unique references auth.users (id) on delete cascade,
  institution  text,
  specialty    text,
  created_at   timestamptz not null default now()
);

-- ---------- 4. students ----------
create table public.students (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null unique references auth.users (id) on delete cascade,
  teacher_id          uuid references public.teachers (id) on delete set null,
  participant_number  text unique,
  study_group         text,
  -- penyandang disabilitas sensorik netra (durasi khusus bila paket kebutuhan disabilitas)
  is_netra            boolean not null default false,
  -- peserta seleksi SDM KDKMP / KNMP (penambahan nilai SKB bila TPK >= 120)
  is_kdkmp_knmp       boolean not null default false,
  tpk_score           numeric(6,2),
  created_at          timestamptz not null default now()
);
-- relasi ke profiles agar data nama dapat digabung (PostgREST embedding)
alter table public.teachers add constraint teachers_profile_fk foreign key (user_id) references public.profiles (id) on delete cascade;
alter table public.students add constraint students_profile_fk foreign key (user_id) references public.profiles (id) on delete cascade;
create index students_teacher_idx on public.students (teacher_id);
create index students_group_idx on public.students (study_group);

-- ---------- 5. access_codes ----------
create table public.access_codes (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique check (code ~ '^[A-Z0-9]{6,20}$'),
  student_id    uuid not null unique references public.students (id) on delete cascade,
  is_active     boolean not null default true,
  expires_at    timestamptz,
  last_used_at  timestamptz,
  created_by    uuid references auth.users (id) on delete set null,
  created_at    timestamptz not null default now()
);

-- ---------- 6. exam_categories ----------
create table public.exam_categories (
  id           uuid primary key default gen_random_uuid(),
  code         text not null unique,
  name         text not null,
  exam_kind    public.exam_kind not null,
  description  text,
  sort_order   int not null default 0
);

-- ---------- 7. exam_packages ----------
create table public.exam_packages (
  id                      uuid primary key default gen_random_uuid(),
  title                   text not null check (length(trim(title)) >= 3),
  description             text,
  exam_kind               public.exam_kind not null,
  category_id             uuid references public.exam_categories (id) on delete set null,
  mode                    public.package_mode not null default 'simulasi',
  need_type               public.need_type not null default 'umum',
  duration_minutes        int not null check (duration_minutes between 1 and 600),
  duration_netra_minutes  int check (duration_netra_minutes between 1 and 600),
  skb_question_count      int check (skb_question_count in (80, 100)),
  apply_tpk_bonus         boolean not null default false,
  shuffle_questions       boolean not null default true,
  show_review             boolean not null default true,
  is_published            boolean not null default false,
  created_by              uuid references auth.users (id) on delete set null,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  constraint skb_requires_count check (exam_kind <> 'SKB' or mode = 'latihan' or skb_question_count is not null),
  constraint tpk_only_skb check (not apply_tpk_bonus or exam_kind = 'SKB')
);

-- ---------- 8. question_banks ----------
create table public.question_banks (
  id           uuid primary key default gen_random_uuid(),
  name         text not null,
  exam_kind    public.exam_kind not null,
  category_id  uuid references public.exam_categories (id) on delete set null,
  description  text,
  created_at   timestamptz not null default now()
);

-- ---------- 9. questions ----------
create table public.questions (
  id             uuid primary key default gen_random_uuid(),
  code           text not null unique,            -- ID unik yang mudah dibaca, mis. TWK-0001
  bank_id        uuid not null references public.question_banks (id) on delete cascade,
  subtest        public.subtest not null,
  materi         text not null check (length(trim(materi)) > 0),
  submateri      text not null check (length(trim(submateri)) > 0),
  difficulty     public.difficulty not null default 'sedang',
  question_text  text not null check (length(trim(question_text)) > 0),
  image_url      text,
  created_by     uuid references auth.users (id) on delete set null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index questions_bank_idx on public.questions (bank_id);
create index questions_subtest_idx on public.questions (subtest, materi);

-- ---------- 10. answer_options ----------
-- weight: TWK/TIU/SKB -> 5 untuk kunci, 0 untuk lainnya. TKP -> 1..5.
create table public.answer_options (
  id           uuid primary key default gen_random_uuid(),
  question_id  uuid not null references public.questions (id) on delete cascade,
  label        char(1) not null check (label in ('A','B','C','D','E')),
  option_text  text not null default '',
  image_url    text,
  weight       int not null check (weight between 0 and 5),
  unique (question_id, label)
);

-- ---------- 11. exam_sessions ----------
create table public.exam_sessions (
  id                uuid primary key default gen_random_uuid(),
  package_id        uuid not null references public.exam_packages (id) on delete cascade,
  student_id        uuid not null references public.students (id) on delete cascade,
  status            public.session_status not null default 'berlangsung',
  need_type         public.need_type not null,
  duration_minutes  int not null,
  question_order    uuid[] not null,
  started_at        timestamptz not null default now(),
  deadline_at       timestamptz not null,
  finished_at       timestamptz,
  finish_reason     text check (finish_reason in ('peserta', 'waktu_habis')),
  last_seen_at      timestamptz not null default now()
);
create index exam_sessions_student_idx on public.exam_sessions (student_id, status);
create unique index one_running_session_per_package
  on public.exam_sessions (student_id, package_id) where status = 'berlangsung';

-- ---------- 12. student_answers ----------
create table public.student_answers (
  session_id   uuid not null references public.exam_sessions (id) on delete cascade,
  question_id  uuid not null references public.questions (id) on delete cascade,
  option_id    uuid references public.answer_options (id) on delete set null,
  is_doubtful  boolean not null default false,
  answered_at  timestamptz not null default now(),
  primary key (session_id, question_id)
);

-- ---------- 13. exam_results ----------
create table public.exam_results (
  id               uuid primary key default gen_random_uuid(),
  session_id       uuid not null unique references public.exam_sessions (id) on delete cascade,
  student_id       uuid not null references public.students (id) on delete cascade,
  package_id       uuid not null references public.exam_packages (id) on delete cascade,
  exam_kind        public.exam_kind not null,
  mode             public.package_mode not null,
  need_type        public.need_type not null,
  score_twk        int,
  score_tiu        int,
  score_tkp        int,
  score_skb_raw    int,
  score_skb_bonus  int,
  total_score      int not null,
  max_score        int not null,
  question_count   int not null,
  answered_count   int not null,
  blank_count      int not null,
  passed           boolean,          -- null = tidak dinilai ambang batas (latihan, SKB, olahragawan)
  pass_detail      jsonb not null default '{}'::jsonb,
  competency       jsonb not null default '[]'::jsonb,
  finished_at      timestamptz not null default now()
);
create index exam_results_student_idx on public.exam_results (student_id, finished_at desc);
create index exam_results_package_idx on public.exam_results (package_id, total_score desc);

-- ---------- 14. score_settings ----------
create table public.score_settings (
  subtest            public.subtest primary key,
  question_count     int,             -- null untuk SKB (ditentukan per paket: 80/100)
  correct_weight     int not null,    -- TWK/TIU/SKB: nilai jawaban benar
  wrong_weight       int not null,
  blank_weight       int not null,
  min_option_weight  int not null,    -- TKP: bobot pilihan terendah
  max_option_weight  int not null,    -- TKP: bobot pilihan tertinggi
  max_score          int,
  regulation_ref     text not null,
  updated_at         timestamptz not null default now(),
  updated_by         uuid references auth.users (id) on delete set null
);

-- Aturan ujian per jenis (durasi, bonus TPK) – bagian dari konfigurasi penilaian
create table public.exam_rules (
  exam_kind               public.exam_kind primary key,
  duration_minutes        int not null,
  duration_netra_minutes  int not null,
  tpk_min_score           int,
  tpk_bonus_percent       int,
  regulation_ref          text not null,
  updated_at              timestamptz not null default now(),
  updated_by              uuid references auth.users (id) on delete set null
);

-- ---------- 15. passing_grade_settings ----------
create table public.passing_grade_settings (
  need_type       public.need_type primary key,
  label           text not null,
  rule            text not null check (rule in ('per_subtest', 'total_and_tiu', 'lowest_applicant')),
  twk_min         int,
  tiu_min         int,
  tkp_min         int,
  total_min       int,
  description     text,
  regulation_ref  text not null,
  updated_at      timestamptz not null default now(),
  updated_by      uuid references auth.users (id) on delete set null
);

-- ---------- 16. leaderboard (nilai terbaik per peserta per paket simulasi SKD) ----------
create table public.leaderboard (
  student_id      uuid not null references public.students (id) on delete cascade,
  package_id      uuid not null references public.exam_packages (id) on delete cascade,
  best_result_id  uuid not null references public.exam_results (id) on delete cascade,
  best_total      int not null,
  best_twk        int not null,
  best_tiu        int not null,
  best_tkp        int not null,
  attempts        int not null default 1,
  achieved_at     timestamptz not null,
  updated_at      timestamptz not null default now(),
  primary key (student_id, package_id)
);

-- ---------- 17. explanations ----------
create table public.explanations (
  id           uuid primary key default gen_random_uuid(),
  question_id  uuid not null unique references public.questions (id) on delete cascade,
  content      text not null,
  image_url    text,
  updated_at   timestamptz not null default now()
);

-- ---------- Tambahan: susunan soal dalam paket ----------
create table public.package_questions (
  package_id   uuid not null references public.exam_packages (id) on delete cascade,
  question_id  uuid not null references public.questions (id) on delete cascade,
  position     int not null default 0,
  primary key (package_id, question_id)
);
create index package_questions_q_idx on public.package_questions (question_id);

-- ---------- updated_at otomatis ----------
create or replace function public.touch_updated_at() returns trigger
language plpgsql as $$ begin new.updated_at := now(); return new; end $$;

create trigger profiles_touch before update on public.profiles for each row execute function public.touch_updated_at();
create trigger packages_touch before update on public.exam_packages for each row execute function public.touch_updated_at();
create trigger questions_touch before update on public.questions for each row execute function public.touch_updated_at();
create trigger explanations_touch before update on public.explanations for each row execute function public.touch_updated_at();
create trigger score_settings_touch before update on public.score_settings for each row execute function public.touch_updated_at();
create trigger exam_rules_touch before update on public.exam_rules for each row execute function public.touch_updated_at();
create trigger passing_touch before update on public.passing_grade_settings for each row execute function public.touch_updated_at();

-- =====================================================================
-- GO ASN 2026 – Migrasi 2: fungsi peran, ujian, dan penilaian (backend)
-- Seluruh penilaian dihitung di database (security definer).
-- Browser tidak pernah menerima bobot/kunci jawaban sebelum ujian selesai.
-- =====================================================================

-- ---------- Normalisasi nama ----------
create or replace function public.normalize_name(p text) returns text
language sql immutable as $$ select lower(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g')) $$;

-- ---------- Peran pengguna aktif ----------
-- Peserta dianggap tidak aktif bila kode aksesnya nonaktif atau kedaluwarsa.
create or replace function public.current_app_role() returns public.app_role
language sql stable security definer set search_path = public as $$
  select case
           when r.role = 'peserta' and not exists (
             select 1 from public.students s
             join public.access_codes c on c.student_id = s.id
             where s.user_id = r.user_id
               and c.is_active
               and (c.expires_at is null or c.expires_at > now())
           ) then null
           else r.role
         end
  from public.user_roles r
  where r.user_id = auth.uid()
$$;

create or replace function public.is_super_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.current_app_role() = 'super_admin', false)
$$;

create or replace function public.current_teacher_id() returns uuid
language sql stable security definer set search_path = public as $$
  select t.id from public.teachers t
  where t.user_id = auth.uid() and public.current_app_role() = 'guru'
$$;

create or replace function public.current_student_id() returns uuid
language sql stable security definer set search_path = public as $$
  select s.id from public.students s
  where s.user_id = auth.uid() and public.current_app_role() = 'peserta'
$$;

create or replace function public.teacher_has_student(p_student_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.students s
    where s.id = p_student_id
      and s.teacher_id is not null
      and s.teacher_id = public.current_teacher_id()
  )
$$;

-- Informasi akun yang sedang masuk (dipakai frontend setelah login)
create or replace function public.get_my_account() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'user_id', auth.uid(),
    'role', public.current_app_role(),
    'raw_role', (select role from public.user_roles where user_id = auth.uid()),
    'full_name', (select full_name from public.profiles where id = auth.uid()),
    'teacher_id', (select id from public.teachers where user_id = auth.uid()),
    'student', (
      select jsonb_build_object(
        'id', s.id, 'participant_number', s.participant_number, 'study_group', s.study_group,
        'is_netra', s.is_netra, 'is_kdkmp_knmp', s.is_kdkmp_knmp, 'tpk_score', s.tpk_score,
        'teacher_name', (select p.full_name from public.teachers t join public.profiles p on p.id = t.user_id where t.id = s.teacher_id)
      )
      from public.students s where s.user_id = auth.uid()
    )
  )
$$;

-- ---------- Login peserta: nama lengkap + kode akses ----------
-- Mengembalikan email teknis akun peserta bila nama & kode cocok dan kode aktif.
-- Frontend lalu masuk dengan email tersebut dan kode akses sebagai kata sandi.
create or replace function public.participant_login_email(p_full_name text, p_code text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_email text;
  v_code_id uuid;
begin
  select u.email, c.id into v_email, v_code_id
  from public.access_codes c
  join public.students s on s.id = c.student_id
  join public.profiles p on p.id = s.user_id
  join auth.users u on u.id = s.user_id
  where c.code = upper(trim(p_code))
    and public.normalize_name(p.full_name) = public.normalize_name(p_full_name)
    and c.is_active
    and (c.expires_at is null or c.expires_at > now());

  if v_code_id is not null then
    update public.access_codes set last_used_at = now() where id = v_code_id;
  end if;
  return v_email;  -- null bila tidak cocok (pesan galat dibuat generik di frontend)
end $$;

-- ---------- Ambang batas SKD ----------
create or replace function public.evaluate_passing(
  p_need public.need_type, p_twk int, p_tiu int, p_tkp int
) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  g public.passing_grade_settings;
  v_total int := coalesce(p_twk, 0) + coalesce(p_tiu, 0) + coalesce(p_tkp, 0);
  v_items jsonb;
  v_ok boolean;
begin
  select * into g from public.passing_grade_settings where need_type = p_need;
  if g.need_type is null then
    return jsonb_build_object('passed', null, 'items', '[]'::jsonb, 'note', 'Ambang batas belum diatur');
  end if;

  if g.rule = 'per_subtest' then
    v_items := jsonb_build_array(
      jsonb_build_object('key', 'TWK', 'label', 'TWK', 'required', g.twk_min, 'value', p_twk, 'ok', p_twk >= g.twk_min),
      jsonb_build_object('key', 'TIU', 'label', 'TIU', 'required', g.tiu_min, 'value', p_tiu, 'ok', p_tiu >= g.tiu_min),
      jsonb_build_object('key', 'TKP', 'label', 'TKP', 'required', g.tkp_min, 'value', p_tkp, 'ok', p_tkp >= g.tkp_min)
    );
    v_ok := p_twk >= g.twk_min and p_tiu >= g.tiu_min and p_tkp >= g.tkp_min;
  elsif g.rule = 'total_and_tiu' then
    v_items := jsonb_build_array(
      jsonb_build_object('key', 'TOTAL', 'label', 'Nilai kumulatif SKD', 'required', g.total_min, 'value', v_total, 'ok', v_total >= g.total_min),
      jsonb_build_object('key', 'TIU', 'label', 'TIU', 'required', g.tiu_min, 'value', p_tiu, 'ok', p_tiu >= g.tiu_min)
    );
    v_ok := v_total >= g.total_min and p_tiu >= g.tiu_min;
  else
    v_items := '[]'::jsonb;
    v_ok := null;  -- olahragawan berprestasi: nilai terendah pelamar, tidak dapat ditentukan dalam simulasi
  end if;

  return jsonb_build_object(
    'need_type', g.need_type, 'label', g.label, 'rule', g.rule,
    'passed', v_ok, 'items', v_items, 'total', v_total,
    'note', g.description, 'regulation_ref', g.regulation_ref
  );
end $$;

-- ---------- Validasi paket terhadap ketentuan resmi ----------
create or replace function public._package_problems(p_package_id uuid) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare
  pkg public.exam_packages;
  v_problems text[] := '{}';
  r record;
  v_count int;
begin
  select * into pkg from public.exam_packages where id = p_package_id;
  if pkg.id is null then return array['Paket tidak ditemukan']; end if;

  select count(*) into v_count from public.package_questions where package_id = pkg.id;
  if v_count = 0 then v_problems := array_append(v_problems, 'Paket belum berisi soal'); end if;

  -- jenis soal harus sesuai jenis ujian
  if exists (
    select 1 from public.package_questions pq join public.questions q on q.id = pq.question_id
    where pq.package_id = pkg.id
      and ((pkg.exam_kind = 'SKD' and q.subtest = 'SKB') or (pkg.exam_kind = 'SKB' and q.subtest <> 'SKB'))
  ) then
    v_problems := v_problems || format('Paket %s hanya boleh berisi soal %s', pkg.exam_kind,
      case when pkg.exam_kind = 'SKD' then 'TWK/TIU/TKP' else 'SKB' end);
  end if;

  -- jumlah soal simulasi wajib sesuai ketentuan
  if pkg.mode = 'simulasi' and pkg.exam_kind = 'SKD' then
    for r in
      select ss.subtest, ss.question_count,
             (select count(*) from public.package_questions pq join public.questions q on q.id = pq.question_id
              where pq.package_id = pkg.id and q.subtest = ss.subtest) as n
      from public.score_settings ss where ss.subtest in ('TWK', 'TIU', 'TKP')
    loop
      if r.n <> r.question_count then
        v_problems := v_problems || format('%s harus %s soal (saat ini %s)', r.subtest, r.question_count, r.n);
      end if;
    end loop;
  elsif pkg.mode = 'simulasi' and pkg.exam_kind = 'SKB' then
    if v_count <> coalesce(pkg.skb_question_count, -1) then
      v_problems := v_problems || format('SKB harus %s soal (saat ini %s)', pkg.skb_question_count, v_count);
    end if;
  end if;

  -- kelengkapan pilihan jawaban
  for r in
    select q.code, q.subtest,
           count(o.id) as n_opt,
           count(o.id) filter (where o.weight > 0) as n_pos,
           min(o.weight) as minw, max(o.weight) as maxw,
           count(o.id) filter (where o.weight = (select max(o2.weight) from public.answer_options o2 where o2.question_id = q.id)) as n_top
    from public.package_questions pq
    join public.questions q on q.id = pq.question_id
    left join public.answer_options o on o.question_id = q.id
    where pq.package_id = pkg.id
    group by q.id, q.code, q.subtest
  loop
    if r.subtest = 'TKP' then
      if r.n_opt <> 5 or r.minw < 1 or r.maxw > 5 then
        v_problems := v_problems || format('Soal %s: TKP wajib 5 pilihan dengan bobot 1–5', r.code);
      end if;
    else
      if r.n_opt < 2 or r.n_pos <> 1 or r.n_top <> 1 then
        v_problems := v_problems || format('Soal %s: wajib memiliki tepat satu kunci jawaban', r.code);
      end if;
    end if;
  end loop;

  return v_problems;
end $$;

create or replace function public.validate_package(p_package_id uuid) returns text[]
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'Akses ditolak' using errcode = '42501'; end if;
  return public._package_problems(p_package_id);
end $$;

create or replace function public._guard_publish() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_problems text[];
begin
  if new.is_published and (tg_op = 'INSERT' or not old.is_published) then
    v_problems := public._package_problems(new.id);
    if array_length(v_problems, 1) > 0 then
      raise exception 'Paket belum dapat diterbitkan: %', array_to_string(v_problems, '; ');
    end if;
  end if;
  return new;
end $$;

create trigger exam_packages_guard_publish
  before update of is_published on public.exam_packages
  for each row execute function public._guard_publish();

-- ---------- Finalisasi & penilaian sesi (internal) ----------
create or replace function public._finalize_session(p_session_id uuid, p_reason text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  s public.exam_sessions;
  pkg public.exam_packages;
  st public.students;
  rules public.exam_rules;
  v_twk int; v_tiu int; v_tkp int; v_skb int;
  v_bonus int := 0;
  v_max int; v_answered int; v_qcount int;
  v_total int;
  v_comp jsonb;
  v_pass jsonb := '{}'::jsonb;
  v_passed boolean;
  v_result uuid;
  v_has_twk boolean; v_has_tiu boolean; v_has_tkp boolean;
  lb public.leaderboard;
begin
  select * into s from public.exam_sessions where id = p_session_id for update;
  if s.id is null then raise exception 'Sesi tidak ditemukan'; end if;
  if s.status = 'selesai' then
    select id into v_result from public.exam_results where session_id = s.id;
    return v_result;
  end if;

  select * into pkg from public.exam_packages where id = s.package_id;
  select * into st from public.students where id = s.student_id;
  select * into rules from public.exam_rules where exam_kind = pkg.exam_kind;

  with q as (
    select qid from unnest(s.question_order) as qid
  ), opt as (
    select o.question_id, max(o.weight) as maxw
    from public.answer_options o where o.question_id in (select qid from q)
    group by o.question_id
  ), sc as (
    select qs.id, qs.subtest, qs.materi, a.option_id,
           case
             when a.option_id is null then ss.blank_weight
             when qs.subtest = 'TKP' then greatest(ss.min_option_weight, least(ss.max_option_weight, ao.weight))
             when ao.weight > 0 and ao.weight = opt.maxw then ss.correct_weight
             else ss.wrong_weight
           end as pts,
           case when qs.subtest = 'TKP' then ss.max_option_weight else ss.correct_weight end as maxpts,
           (a.option_id is not null and qs.subtest <> 'TKP' and ao.weight > 0 and ao.weight = opt.maxw) as is_correct
    from q
    join public.questions qs on qs.id = q.qid
    join public.score_settings ss on ss.subtest = qs.subtest
    left join opt on opt.question_id = qs.id
    left join public.student_answers a on a.session_id = s.id and a.question_id = qs.id
    left join public.answer_options ao on ao.id = a.option_id
  )
  select
    coalesce(sum(pts) filter (where subtest = 'TWK'), 0),
    coalesce(sum(pts) filter (where subtest = 'TIU'), 0),
    coalesce(sum(pts) filter (where subtest = 'TKP'), 0),
    coalesce(sum(pts) filter (where subtest = 'SKB'), 0),
    coalesce(sum(maxpts), 0),
    count(option_id),
    count(*),
    bool_or(subtest = 'TWK'), bool_or(subtest = 'TIU'), bool_or(subtest = 'TKP'),
    (select coalesce(jsonb_agg(c order by c ->> 'subtest', c ->> 'materi'), '[]'::jsonb)
       from (select jsonb_build_object(
                      'subtest', subtest, 'materi', materi,
                      'score', sum(pts), 'max', sum(maxpts),
                      'questions', count(*), 'answered', count(option_id),
                      'correct', count(*) filter (where is_correct)) as c
             from sc group by subtest, materi) x)
  into v_twk, v_tiu, v_tkp, v_skb, v_max, v_answered, v_qcount, v_has_twk, v_has_tiu, v_has_tkp, v_comp
  from sc;

  if pkg.exam_kind = 'SKB' then
    if pkg.apply_tpk_bonus and st.is_kdkmp_knmp and st.tpk_score is not null
       and st.tpk_score >= coalesce(rules.tpk_min_score, 120) then
      v_bonus := round(v_max * coalesce(rules.tpk_bonus_percent, 10) / 100.0);
    end if;
    v_total := least(v_skb + v_bonus, v_max);   -- nilai akhir tidak melebihi nilai maksimal SKB
    v_pass := jsonb_build_object('passed', null,
      'note', 'Simulasi SKB tidak memiliki ambang batas dalam KepmenPANRB 674/2026.',
      'tpk_bonus', jsonb_build_object('applied', v_bonus > 0, 'bonus', v_bonus,
                                      'tpk_score', st.tpk_score, 'tpk_min', rules.tpk_min_score));
    v_passed := null;
  else
    v_total := v_twk + v_tiu + v_tkp;
    if pkg.mode = 'simulasi' then
      v_pass := public.evaluate_passing(s.need_type, v_twk, v_tiu, v_tkp);
      v_passed := (v_pass ->> 'passed')::boolean;
    else
      v_pass := jsonb_build_object('passed', null,
        'note', 'Latihan per materi tidak dinilai terhadap ambang batas SKD.');
      v_passed := null;
    end if;
  end if;

  insert into public.exam_results (
    session_id, student_id, package_id, exam_kind, mode, need_type,
    score_twk, score_tiu, score_tkp, score_skb_raw, score_skb_bonus,
    total_score, max_score, question_count, answered_count, blank_count,
    passed, pass_detail, competency, finished_at
  ) values (
    s.id, s.student_id, s.package_id, pkg.exam_kind, pkg.mode, s.need_type,
    case when pkg.exam_kind = 'SKD' and v_has_twk then v_twk end,
    case when pkg.exam_kind = 'SKD' and v_has_tiu then v_tiu end,
    case when pkg.exam_kind = 'SKD' and v_has_tkp then v_tkp end,
    case when pkg.exam_kind = 'SKB' then v_skb end,
    case when pkg.exam_kind = 'SKB' then v_bonus end,
    v_total, v_max, v_qcount, v_answered, v_qcount - v_answered,
    v_passed, v_pass, v_comp, least(now(), s.deadline_at + interval '1 minute')
  ) returning id into v_result;

  update public.exam_sessions
     set status = 'selesai',
         finished_at = least(now(), s.deadline_at + interval '1 minute'),
         finish_reason = p_reason
   where id = s.id;

  -- leaderboard: hanya simulasi SKD lengkap, simpan nilai tertinggi
  if pkg.exam_kind = 'SKD' and pkg.mode = 'simulasi' then
    select * into lb from public.leaderboard where student_id = s.student_id and package_id = s.package_id for update;
    if lb.student_id is null then
      insert into public.leaderboard (student_id, package_id, best_result_id, best_total, best_twk, best_tiu, best_tkp, attempts, achieved_at)
      values (s.student_id, s.package_id, v_result, v_total, v_twk, v_tiu, v_tkp, 1, now());
    else
      update public.leaderboard set
        attempts = lb.attempts + 1,
        updated_at = now(),
        best_result_id = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_result else lb.best_result_id end,
        best_total     = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_total else lb.best_total end,
        best_twk       = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_twk else lb.best_twk end,
        best_tiu       = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_tiu else lb.best_tiu end,
        best_tkp       = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_tkp else lb.best_tkp end,
        achieved_at    = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then now() else lb.achieved_at end
      where student_id = s.student_id and package_id = s.package_id;
    end if;
  end if;

  return v_result;
end $$;

-- Menutup semua sesi yang waktunya habis (dapat dijadwalkan dengan pg_cron)
create or replace function public.finalize_expired_sessions() returns int
language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in select id from public.exam_sessions where status = 'berlangsung' and deadline_at < now() - interval '30 seconds' loop
    perform public._finalize_session(r.id, 'waktu_habis');
    n := n + 1;
  end loop;
  return n;
end $$;

-- ---------- Peserta: daftar paket ----------
create or replace function public.list_student_packages() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_student public.students;
begin
  select * into v_student from public.students where id = public.current_student_id();
  if v_student.id is null then raise exception 'Akses ditolak' using errcode = '42501'; end if;

  return coalesce((
    select jsonb_agg(x order by x ->> 'exam_kind', x ->> 'mode' desc, x ->> 'title')
    from (
      select jsonb_build_object(
        'id', p.id, 'title', p.title, 'description', p.description,
        'exam_kind', p.exam_kind, 'mode', p.mode, 'need_type', p.need_type,
        'category', c.name, 'category_code', c.code,
        'question_count', (select count(*) from public.package_questions pq where pq.package_id = p.id),
        'subtests', (select coalesce(jsonb_agg(distinct q.subtest), '[]'::jsonb)
                     from public.package_questions pq join public.questions q on q.id = pq.question_id
                     where pq.package_id = p.id),
        'duration_minutes', case when v_student.is_netra and p.need_type = 'disabilitas'
                                 then coalesce(p.duration_netra_minutes, p.duration_minutes)
                                 else p.duration_minutes end,
        'skb_question_count', p.skb_question_count,
        'attempts', (select count(*) from public.exam_results r where r.package_id = p.id and r.student_id = v_student.id),
        'best_score', (select max(total_score) from public.exam_results r where r.package_id = p.id and r.student_id = v_student.id),
        'max_score', (select max(max_score) from public.exam_results r where r.package_id = p.id and r.student_id = v_student.id),
        'running_session_id', (select id from public.exam_sessions es
                               where es.package_id = p.id and es.student_id = v_student.id and es.status = 'berlangsung'
                                 and es.deadline_at > now())
      ) as x
      from public.exam_packages p
      left join public.exam_categories c on c.id = p.category_id
      where p.is_published
    ) t
  ), '[]'::jsonb);
end $$;

-- ---------- Peserta: memulai / melanjutkan ujian ----------
create or replace function public.start_exam(p_package_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_student public.students;
  pkg public.exam_packages;
  v_existing public.exam_sessions;
  v_order uuid[];
  v_dur int;
  v_problems text[];
  v_id uuid;
begin
  select * into v_student from public.students where id = public.current_student_id();
  if v_student.id is null then raise exception 'Hanya peserta dengan kode akses aktif yang dapat memulai ujian' using errcode = '42501'; end if;

  select * into pkg from public.exam_packages where id = p_package_id and is_published;
  if pkg.id is null then raise exception 'Paket tidak ditemukan atau belum diterbitkan'; end if;

  -- pemulihan sesi: lanjutkan sesi yang masih berjalan
  select * into v_existing from public.exam_sessions
   where student_id = v_student.id and package_id = pkg.id and status = 'berlangsung';
  if v_existing.id is not null then
    if v_existing.deadline_at > now() then return v_existing.id; end if;
    perform public._finalize_session(v_existing.id, 'waktu_habis');
  end if;

  v_problems := public._package_problems(pkg.id);
  if array_length(v_problems, 1) > 0 then
    raise exception 'Paket belum siap: %', array_to_string(v_problems, '; ');
  end if;

  select array_agg(pq.question_id order by q.subtest,
                   case when pkg.shuffle_questions then random() else 0 end,
                   pq.position, q.code)
    into v_order
  from public.package_questions pq
  join public.questions q on q.id = pq.question_id
  where pq.package_id = pkg.id;

  v_dur := case when v_student.is_netra and pkg.need_type = 'disabilitas'
                then coalesce(pkg.duration_netra_minutes, pkg.duration_minutes)
                else pkg.duration_minutes end;

  insert into public.exam_sessions (package_id, student_id, need_type, duration_minutes, question_order, deadline_at)
  values (pkg.id, v_student.id, pkg.need_type, v_dur, v_order, now() + make_interval(mins => v_dur))
  returning id into v_id;
  return v_id;
end $$;

-- ---------- Peserta: memuat sesi (tanpa kunci jawaban) ----------
create or replace function public.get_exam_session(p_session_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.exam_sessions;
begin
  select * into s from public.exam_sessions where id = p_session_id;
  if s.id is null or s.student_id is distinct from public.current_student_id() then
    raise exception 'Sesi ujian tidak ditemukan' using errcode = '42501';
  end if;

  if s.status = 'berlangsung' and now() > s.deadline_at then
    perform public._finalize_session(s.id, 'waktu_habis');
    select * into s from public.exam_sessions where id = p_session_id;
  end if;

  if s.status = 'berlangsung' then
    update public.exam_sessions set last_seen_at = now() where id = s.id;
  end if;

  return jsonb_build_object(
    'session', jsonb_build_object(
      'id', s.id, 'status', s.status, 'started_at', s.started_at, 'deadline_at', s.deadline_at,
      'server_now', now(), 'duration_minutes', s.duration_minutes, 'need_type', s.need_type),
    'package', (select jsonb_build_object('id', p.id, 'title', p.title, 'exam_kind', p.exam_kind, 'mode', p.mode)
                from public.exam_packages p where p.id = s.package_id),
    'participant', (select jsonb_build_object('full_name', pr.full_name, 'participant_number', st.participant_number)
                    from public.students st join public.profiles pr on pr.id = st.user_id where st.id = s.student_id),
    'questions', case when s.status = 'berlangsung' then (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', q.id, 'number', o.n, 'subtest', q.subtest,
                 'question_text', q.question_text, 'image_url', q.image_url,
                 'options', (select coalesce(jsonb_agg(jsonb_build_object(
                                 'id', ao.id, 'label', ao.label, 'option_text', ao.option_text, 'image_url', ao.image_url)
                               order by ao.label), '[]'::jsonb)
                             from public.answer_options ao where ao.question_id = q.id)
               ) order by o.n), '[]'::jsonb)
        from unnest(s.question_order) with ordinality as o(qid, n)
        join public.questions q on q.id = o.qid)
      else '[]'::jsonb end,
    'answers', (select coalesce(jsonb_agg(jsonb_build_object(
                   'question_id', a.question_id, 'option_id', a.option_id, 'is_doubtful', a.is_doubtful)), '[]'::jsonb)
                from public.student_answers a where a.session_id = s.id),
    'result_id', (select id from public.exam_results where session_id = s.id)
  );
end $$;

-- ---------- Peserta: menyimpan jawaban (satu atau banyak sekaligus) ----------
-- p_answers: [{"question_id": "...", "option_id": "..."|null, "is_doubtful": bool}]
create or replace function public.save_answers(p_session_id uuid, p_answers jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  s public.exam_sessions;
  a jsonb;
  v_q uuid; v_o uuid; v_d boolean;
  n int := 0;
begin
  select * into s from public.exam_sessions where id = p_session_id;
  if s.id is null or s.student_id is distinct from public.current_student_id() then
    raise exception 'Sesi ujian tidak ditemukan' using errcode = '42501';
  end if;
  if s.status <> 'berlangsung' then
    raise exception 'Ujian sudah selesai' using errcode = 'P0001', hint = 'finished';
  end if;
  -- toleransi 20 detik untuk latensi jaringan
  if now() > s.deadline_at + interval '20 seconds' then
    perform public._finalize_session(s.id, 'waktu_habis');
    raise exception 'Waktu ujian telah habis' using errcode = 'P0001', hint = 'finished';
  end if;

  for a in select * from jsonb_array_elements(coalesce(p_answers, '[]'::jsonb)) loop
    v_q := (a ->> 'question_id')::uuid;
    v_o := nullif(a ->> 'option_id', '')::uuid;
    v_d := coalesce((a ->> 'is_doubtful')::boolean, false);

    if not (v_q = any (s.question_order)) then
      raise exception 'Soal tidak termasuk dalam sesi ini';
    end if;
    if v_o is not null and not exists (
      select 1 from public.answer_options where id = v_o and question_id = v_q
    ) then
      raise exception 'Pilihan jawaban tidak valid';
    end if;

    if v_o is null and not v_d then
      delete from public.student_answers where session_id = s.id and question_id = v_q;
    else
      insert into public.student_answers (session_id, question_id, option_id, is_doubtful, answered_at)
      values (s.id, v_q, v_o, v_d, now())
      on conflict (session_id, question_id)
      do update set option_id = excluded.option_id, is_doubtful = excluded.is_doubtful, answered_at = now();
    end if;
    n := n + 1;
  end loop;

  update public.exam_sessions set last_seen_at = now() where id = s.id;
  return jsonb_build_object('saved', n, 'server_now', now());
end $$;

-- ---------- Peserta: mengakhiri ujian ----------
create or replace function public.finish_exam(p_session_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare s public.exam_sessions;
begin
  select * into s from public.exam_sessions where id = p_session_id;
  if s.id is null or s.student_id is distinct from public.current_student_id() then
    raise exception 'Sesi ujian tidak ditemukan' using errcode = '42501';
  end if;
  return public._finalize_session(s.id, case when now() > s.deadline_at then 'waktu_habis' else 'peserta' end);
end $$;

-- ---------- Hasil + pembahasan (setelah ujian selesai) ----------
create or replace function public.get_result_review(p_result_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  r public.exam_results;
  s public.exam_sessions;
  pkg public.exam_packages;
  v_can_review boolean;
begin
  select * into r from public.exam_results where id = p_result_id;
  if r.id is null then raise exception 'Hasil tidak ditemukan' using errcode = '42501'; end if;

  if not (public.is_super_admin()
          or r.student_id = public.current_student_id()
          or public.teacher_has_student(r.student_id)) then
    raise exception 'Hasil tidak ditemukan' using errcode = '42501';
  end if;

  select * into s from public.exam_sessions where id = r.session_id;
  select * into pkg from public.exam_packages where id = r.package_id;
  v_can_review := s.status = 'selesai' and (pkg.show_review or public.current_app_role() in ('super_admin', 'guru'));

  return jsonb_build_object(
    'result', to_jsonb(r),
    'package', jsonb_build_object('id', pkg.id, 'title', pkg.title, 'exam_kind', pkg.exam_kind, 'mode', pkg.mode,
                                  'need_type', pkg.need_type, 'show_review', pkg.show_review),
    'session', jsonb_build_object('started_at', s.started_at, 'finished_at', s.finished_at,
                                  'finish_reason', s.finish_reason, 'duration_minutes', s.duration_minutes),
    'participant', (select jsonb_build_object('full_name', pr.full_name, 'participant_number', st.participant_number,
                                              'study_group', st.study_group)
                    from public.students st join public.profiles pr on pr.id = st.user_id where st.id = r.student_id),
    'passing', (select coalesce(jsonb_agg(to_jsonb(g) order by g.need_type), '[]'::jsonb) from public.passing_grade_settings g),
    'review', case when v_can_review then (
      select coalesce(jsonb_agg(jsonb_build_object(
               'number', o.n, 'id', q.id, 'code', q.code, 'subtest', q.subtest,
               'materi', q.materi, 'submateri', q.submateri,
               'question_text', q.question_text, 'image_url', q.image_url,
               'chosen_option_id', a.option_id, 'is_doubtful', coalesce(a.is_doubtful, false),
               'options', (select coalesce(jsonb_agg(jsonb_build_object(
                               'id', ao.id, 'label', ao.label, 'option_text', ao.option_text,
                               'image_url', ao.image_url, 'weight', ao.weight) order by ao.label), '[]'::jsonb)
                           from public.answer_options ao where ao.question_id = q.id),
               'explanation', (select e.content from public.explanations e where e.question_id = q.id),
               'explanation_image_url', (select e.image_url from public.explanations e where e.question_id = q.id)
             ) order by o.n), '[]'::jsonb)
      from unnest(s.question_order) with ordinality as o(qid, n)
      join public.questions q on q.id = o.qid
      left join public.student_answers a on a.session_id = s.id and a.question_id = q.id)
    else null end
  );
end $$;

-- ---------- Leaderboard (nilai tertinggi; seri: TKP, TIU, TWK) ----------
create or replace function public.get_leaderboard(
  p_package_id uuid default null,
  p_from timestamptz default null,
  p_to timestamptz default null,
  p_group text default null,
  p_only_mine boolean default false
) returns table (
  rank bigint, student_id uuid, full_name text, study_group text,
  best_total int, score_twk int, score_tiu int, score_tkp int,
  attempts bigint, best_at timestamptz, is_me boolean
)
language sql stable security definer set search_path = public as $$
  with allowed as (
    select public.current_app_role() is not null as ok
  ), r as (
    select er.*
    from public.exam_results er
    join public.students st on st.id = er.student_id
    where (select ok from allowed)
      and er.exam_kind = 'SKD' and er.mode = 'simulasi'
      and (p_package_id is null or er.package_id = p_package_id)
      and (p_from is null or er.finished_at >= p_from)
      and (p_to is null or er.finished_at < p_to)
      and (p_group is null or st.study_group = p_group)
      and (not p_only_mine or st.teacher_id = public.current_teacher_id())
  ), best as (
    select distinct on (r.student_id) r.student_id, r.total_score, r.score_twk, r.score_tiu, r.score_tkp, r.finished_at
    from r
    order by r.student_id, r.total_score desc, r.score_tkp desc, r.score_tiu desc, r.score_twk desc, r.finished_at asc
  ), cnt as (
    select r.student_id, count(*) as c from r group by r.student_id
  )
  select rank() over (order by b.total_score desc, b.score_tkp desc, b.score_tiu desc, b.score_twk desc),
         b.student_id, pr.full_name, st.study_group,
         b.total_score, b.score_twk, b.score_tiu, b.score_tkp,
         cnt.c, b.finished_at,
         b.student_id = public.current_student_id()
  from best b
  join cnt on cnt.student_id = b.student_id
  join public.students st on st.id = b.student_id
  join public.profiles pr on pr.id = st.user_id
  order by 1, pr.full_name
  limit 1000
$$;

create or replace function public.list_study_groups() returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct study_group order by study_group), '{}')
  from public.students
  where study_group is not null and public.current_app_role() is not null
$$;

create or replace function public.list_ranking_packages() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title) order by title), '[]'::jsonb)
  from public.exam_packages
  where exam_kind = 'SKD' and mode = 'simulasi' and public.current_app_role() is not null
    and (is_published or public.is_super_admin())
$$;

-- ---------- Dashboard super admin ----------
create or replace function public.admin_dashboard_stats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'Akses ditolak' using errcode = '42501'; end if;
  return jsonb_build_object(
    'students', (select count(*) from public.students),
    'teachers', (select count(*) from public.teachers),
    'packages_skd', (select count(*) from public.exam_packages where exam_kind = 'SKD'),
    'packages_skb', (select count(*) from public.exam_packages where exam_kind = 'SKB'),
    'question_banks', (select count(*) from public.question_banks),
    'questions', (select count(*) from public.questions),
    'sessions_done', (select count(*) from public.exam_results),
    'sessions_running', (select count(*) from public.exam_sessions where status = 'berlangsung' and deadline_at > now()),
    'avg_skd', (select round(avg(total_score)::numeric, 1) from public.exam_results where exam_kind = 'SKD' and mode = 'simulasi'),
    'avg_skb', (select round(avg(total_score)::numeric, 1) from public.exam_results where exam_kind = 'SKB'),
    'students_passed', (select count(distinct student_id) from public.exam_results where passed is true),
    'students_not_passed', (select count(distinct r.student_id) from public.exam_results r
                            where r.passed is false
                              and not exists (select 1 from public.exam_results r2 where r2.student_id = r.student_id and r2.passed is true)),
    'active_codes', (select count(*) from public.access_codes where is_active and (expires_at is null or expires_at > now())),
    'recent', (select coalesce(jsonb_agg(x order by (x ->> 'finished_at') desc), '[]'::jsonb) from (
        select jsonb_build_object('id', r.id, 'full_name', pr.full_name, 'package', p.title,
                                  'total_score', r.total_score, 'max_score', r.max_score,
                                  'passed', r.passed, 'finished_at', r.finished_at) as x
        from public.exam_results r
        join public.students st on st.id = r.student_id
        join public.profiles pr on pr.id = st.user_id
        join public.exam_packages p on p.id = r.package_id
        order by r.finished_at desc limit 8) t)
  );
end $$;

-- ---------- Bootstrap super admin (jalankan dari SQL Editor) ----------
create or replace function public.make_super_admin(p_email text, p_full_name text default 'Super Admin') returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid;
begin
  select id into v_uid from auth.users where lower(email) = lower(trim(p_email));
  if v_uid is null then raise exception 'Akun % belum ada. Buat dulu di Authentication > Users.', p_email; end if;
  insert into public.profiles (id, full_name, email) values (v_uid, p_full_name, lower(trim(p_email)))
    on conflict (id) do update set full_name = excluded.full_name;
  insert into public.user_roles (user_id, role) values (v_uid, 'super_admin')
    on conflict (user_id) do update set role = 'super_admin';
end $$;

-- ---------- Hak eksekusi ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function public.participant_login_email(text, text) to anon, authenticated;
grant execute on function
  public.current_app_role(), public.is_super_admin(), public.current_teacher_id(), public.current_student_id(),
  public.teacher_has_student(uuid), public.get_my_account(), public.evaluate_passing(public.need_type, int, int, int),
  public.validate_package(uuid), public.list_student_packages(), public.start_exam(uuid), public.get_exam_session(uuid),
  public.save_answers(uuid, jsonb), public.finish_exam(uuid), public.get_result_review(uuid),
  public.get_leaderboard(uuid, timestamptz, timestamptz, text, boolean), public.list_study_groups(),
  public.list_ranking_packages(), public.admin_dashboard_stats(), public.normalize_name(text)
to authenticated;
-- fungsi internal hanya untuk pemilik database / service role
revoke execute on function public._finalize_session(uuid, text), public._package_problems(uuid),
  public.finalize_expired_sessions(), public.make_super_admin(text, text) from authenticated;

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

-- Bank soal awal GO ASN 2026 (110 soal SKD, kisi-kisi KepmenPANRB 674/2026)
-- Dibuat otomatis oleh tools/build_seed.py. Aman dijalankan ulang (on conflict do nothing).
insert into public.question_banks (id, name, exam_kind, category_id, description) values ('a38c55f6-192e-5b8d-8251-d86d5af287bd', 'Bank Soal SKD 2026 – Paket Awal', 'SKD', (select id from public.exam_categories where code = 'SKD'), '110 soal awal sesuai kisi-kisi KepmenPANRB 674/2026') on conflict (id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('2b6d4719-df58-5266-9c37-940204cd388d', 'TWK-0001', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Nasionalisme', 'Kepentingan nasional', 'sedang', 'Seorang ASN lulusan universitas luar negeri ditawari pekerjaan bergaji tinggi di perusahaan multinasional. Ia memilih kembali mengabdi di daerah asalnya yang tertinggal untuk membangun sistem layanan kesehatan berbasis desa. Sikap tersebut paling tepat mencerminkan ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('db8de9c0-d21a-5016-aa9c-468aaea5e4d3', '2b6d4719-df58-5266-9c37-940204cd388d', 'A', 'Patriotisme, karena berjuang menghadapi ancaman dari luar negeri.', 0), ('0f922432-a39f-5d02-b420-71f605797b15', '2b6d4719-df58-5266-9c37-940204cd388d', 'B', 'Nasionalisme, karena menempatkan kepentingan bangsa di atas kepentingan pribadi.', 5), ('584bc354-86f8-505a-8f10-017f9ccc749e', '2b6d4719-df58-5266-9c37-940204cd388d', 'C', 'Chauvinisme, karena menganggap bangsanya lebih unggul daripada bangsa lain.', 0), ('82337d88-1ec6-5042-bba8-3987594dbcc8', '2b6d4719-df58-5266-9c37-940204cd388d', 'D', 'Primordialisme, karena lebih mengutamakan daerah asalnya.', 0), ('c0d7a0b7-2cfb-5d81-8c79-0ad825d14577', '2b6d4719-df58-5266-9c37-940204cd388d', 'E', 'Kosmopolitanisme, karena memanfaatkan ilmu dari luar negeri.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('2b6d4719-df58-5266-9c37-940204cd388d', 'Mengutamakan pengabdian bagi bangsa di atas keuntungan pribadi adalah inti nasionalisme.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('62e57a51-14a1-586c-9418-3e6ca697adfd', 'TWK-0002', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Nasionalisme', 'Cita-cita dan tujuan nasional', 'sedang', 'Pemerintah menjalankan program wajib belajar 12 tahun, Kartu Indonesia Pintar, dan pembangunan sekolah di daerah perbatasan. Program tersebut merupakan upaya mewujudkan tujuan nasional dalam Pembukaan UUD 1945 alinea keempat, yaitu ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('1e7405b6-2a6e-50fa-adfb-2b34c1eee4be', '62e57a51-14a1-586c-9418-3e6ca697adfd', 'A', 'Melindungi segenap bangsa Indonesia dan seluruh tumpah darah Indonesia.', 0), ('3792022a-8790-52de-803d-e0f91f068800', '62e57a51-14a1-586c-9418-3e6ca697adfd', 'B', 'Memajukan kesejahteraan umum.', 0), ('313778ee-a2fb-5209-84f9-b1b46666669a', '62e57a51-14a1-586c-9418-3e6ca697adfd', 'C', 'Mencerdaskan kehidupan bangsa.', 5), ('0428a3e1-f6de-5f55-b12d-6310c38d59bf', '62e57a51-14a1-586c-9418-3e6ca697adfd', 'D', 'Ikut melaksanakan ketertiban dunia.', 0), ('7eb7d18c-4667-5ef2-b8d9-3802e217b33e', '62e57a51-14a1-586c-9418-3e6ca697adfd', 'E', 'Mewujudkan keadilan sosial bagi seluruh rakyat Indonesia.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('62e57a51-14a1-586c-9418-3e6ca697adfd', 'Program pendidikan mewujudkan tujuan “mencerdaskan kehidupan bangsa”.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('613b9bb7-56cd-5798-a954-240c493ef13a', 'TWK-0003', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Nasionalisme', 'Identitas nasional', 'sedang', 'Batik telah diakui UNESCO sebagai Warisan Budaya Takbenda pada 2 Oktober 2009. Meski demikian, klaim pihak asing atas motif batik masih kerap muncul. Sikap warga negara yang paling tepat untuk menjaga batik sebagai identitas nasional adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('153fa4d3-95ba-54c8-8567-d1cf3e654fbe', '613b9bb7-56cd-5798-a954-240c493ef13a', 'A', 'Memprotes keras negara lain yang mengklaim batik melalui media sosial.', 0), ('cfc27be4-6786-5b58-864e-a60298481398', '613b9bb7-56cd-5798-a954-240c493ef13a', 'B', 'Melarang warga negara asing mengenakan batik.', 0), ('635f2002-8c83-5da9-8820-47099e7e0cbb', '613b9bb7-56cd-5798-a954-240c493ef13a', 'C', 'Menyerahkan sepenuhnya perlindungan batik kepada pemerintah.', 0), ('48f75ec1-a6f4-5ad7-b1b0-eef275aad2f6', '613b9bb7-56cd-5798-a954-240c493ef13a', 'D', 'Mengenakan, mempelajari, dan mempromosikan batik serta mendaftarkan motif daerah sebagai kekayaan intelektual komunal.', 5), ('fda5d602-5a8f-5b62-b5d9-07e1e68a8571', '613b9bb7-56cd-5798-a954-240c493ef13a', 'E', 'Menolak semua produk tekstil impor yang beredar di Indonesia.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('613b9bb7-56cd-5798-a954-240c493ef13a', 'Menjaga identitas dilakukan dengan memakai, melestarikan, dan melindungi batik secara hukum.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('20f873b1-9244-5e1b-9f0b-79407dd1484d', 'TWK-0004', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Nasionalisme', 'Kepentingan nasional', 'sulit', 'Pemerintah melarang ekspor bijih nikel mentah dan mewajibkan pengolahan di dalam negeri, meskipun kebijakan itu digugat di WTO. Kebijakan tersebut paling tepat dilandasi oleh ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('cc744130-182e-5d49-ae32-c9f840765715', '20f873b1-9244-5e1b-9f0b-79407dd1484d', 'A', 'Kepentingan nasional untuk meningkatkan nilai tambah sumber daya alam bagi sebesar-besar kemakmuran rakyat sesuai Pasal 33 ayat (3) UUD 1945.', 5), ('57ba1f74-f19b-5778-9cad-07df2eff6728', '20f873b1-9244-5e1b-9f0b-79407dd1484d', 'B', 'Keinginan untuk menutup diri dari perdagangan internasional.', 0), ('f47eb81a-1b0a-5f02-9524-920e687563b4', '20f873b1-9244-5e1b-9f0b-79407dd1484d', 'C', 'Upaya melindungi investor asing yang telah membangun smelter.', 0), ('f93ec799-dd7e-5c84-a31f-ea3a0cc3c954', '20f873b1-9244-5e1b-9f0b-79407dd1484d', 'D', 'Sikap chauvinistik terhadap negara-negara pengimpor nikel.', 0), ('5cef52e9-451e-552a-84f5-77d0b8c027fd', '20f873b1-9244-5e1b-9f0b-79407dd1484d', 'E', 'Kewajiban mematuhi seluruh putusan organisasi perdagangan dunia.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('20f873b1-9244-5e1b-9f0b-79407dd1484d', 'Hilirisasi menjalankan amanat Pasal 33 ayat (3): kekayaan alam untuk kemakmuran rakyat.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('e9d40020-45a7-5a27-be32-8c3923d01917', 'TWK-0005', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Nasionalisme', 'Cinta tanah air', 'sedang', 'Perkembangan media digital membuka peluang sekaligus tantangan bagi semangat kebangsaan generasi muda. Wujud nasionalisme generasi muda di era digital yang paling tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('4c0b05f2-2e70-5a0e-9f6b-0da37bb9d86a', 'e9d40020-45a7-5a27-be32-8c3923d01917', 'A', 'Menolak seluruh budaya dan produk asing yang masuk melalui internet.', 0), ('d3ce12ba-ee76-56ac-98d5-40b8124e783a', 'e9d40020-45a7-5a27-be32-8c3923d01917', 'B', 'Membandingkan bangsa lain secara merendahkan di kolom komentar.', 0), ('50dda726-bac8-505b-b163-9492b65404d1', 'e9d40020-45a7-5a27-be32-8c3923d01917', 'C', 'Menyebarkan berita yang membela pemerintah tanpa memeriksa kebenarannya.', 0), ('c7d28790-f583-505a-bee1-80a84ac6065c', 'e9d40020-45a7-5a27-be32-8c3923d01917', 'D', 'Hanya membeli produk bermerek luar negeri agar terlihat modern.', 0), ('0a1a15ba-46e3-5d0f-bac1-abc50a7f1431', 'e9d40020-45a7-5a27-be32-8c3923d01917', 'E', 'Membuat konten yang memperkenalkan produk UMKM dan budaya lokal ke pasar global.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('e9d40020-45a7-5a27-be32-8c3923d01917', 'Mempromosikan produk dan budaya lokal adalah nasionalisme yang terbuka dan produktif.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 'TWK-0006', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Nasionalisme', 'Kesadaran berbangsa dan bernegara', 'mudah', 'Ir. Soekarno dalam pidato 1 Juni 1945 mengutip pandangan Ernest Renan tentang syarat terbentuknya bangsa. Menurut Ernest Renan, bangsa terbentuk karena adanya ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('f999af06-654f-5b24-8fee-96e3767e6362', 'e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 'A', 'Kesamaan bahasa yang digunakan sehari-hari.', 0), ('70dddb3f-03cd-53b5-8caf-19f3e2524a4e', 'e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 'B', 'Kesamaan ras dan keturunan.', 0), ('39355774-2aee-5c18-a505-d2becac33598', 'e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 'C', 'Keinginan untuk hidup bersama (*le désir d’être ensemble*).', 5), ('8de9d70d-ccf7-5ed2-8a08-cabd7b19857a', 'e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 'D', 'Kesatuan wilayah secara geopolitik.', 0), ('e5d990ec-0fa0-516d-9cf2-018b1479adbe', 'e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 'E', 'Kesamaan agama dan kepercayaan.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 'Renan menekankan keinginan untuk bersatu; Soekarno menambahkan unsur geopolitik.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('2ec39230-2332-50ac-b766-1cdccfa1fc69', 'TWK-0007', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bela Negara', 'Dasar hukum bela negara', 'sedang', 'Bela negara bukan hanya tugas TNI dan Polri, melainkan hak dan kewajiban seluruh warga negara. Ketentuan bahwa setiap warga negara berhak dan wajib ikut serta dalam upaya pembelaan negara tercantum dalam UUD 1945 ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('38c3ce27-d50b-5be2-9b17-46c33f040f89', '2ec39230-2332-50ac-b766-1cdccfa1fc69', 'A', 'Pasal 30 ayat (1)', 0), ('b5060efd-8197-5082-a92d-97c66bdd57dd', '2ec39230-2332-50ac-b766-1cdccfa1fc69', 'B', 'Pasal 28E ayat (1)', 0), ('331bf3b9-778a-51e1-b46c-44aff8696250', '2ec39230-2332-50ac-b766-1cdccfa1fc69', 'C', 'Pasal 31 ayat (1)', 0), ('a532275e-3a88-50eb-ba13-65767b7f6aa7', '2ec39230-2332-50ac-b766-1cdccfa1fc69', 'D', 'Pasal 27 ayat (3)', 5), ('e4cecc25-5544-5473-b7c5-967400bc35c5', '2ec39230-2332-50ac-b766-1cdccfa1fc69', 'E', 'Pasal 26 ayat (1)', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('2ec39230-2332-50ac-b766-1cdccfa1fc69', 'Pasal 27 ayat (3) mengatur hak dan kewajiban bela negara; Pasal 30 ayat (1) tentang pertahanan dan keamanan.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('022aa5fd-ef87-51f5-a30f-eb472115b929', 'TWK-0008', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bela Negara', 'Nilai dasar bela negara', 'sedang', 'Undang-Undang Nomor 23 Tahun 2019 tentang Pengelolaan Sumber Daya Nasional untuk Pertahanan Negara menetapkan nilai dasar bela negara. Berikut yang **bukan** termasuk nilai dasar bela negara adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('4e0467ae-d5b0-5d66-b308-002676b37465', '022aa5fd-ef87-51f5-a30f-eb472115b929', 'A', 'Cinta tanah air.', 0), ('f8336e38-fabd-5e15-90d0-e9b5d7ba1264', '022aa5fd-ef87-51f5-a30f-eb472115b929', 'B', 'Tunduk pada kepentingan kelompok mayoritas.', 5), ('dc805bfa-a7dc-51ba-9bf7-0dd5101810ca', '022aa5fd-ef87-51f5-a30f-eb472115b929', 'C', 'Setia kepada Pancasila sebagai ideologi negara.', 0), ('087c15de-cd44-5418-ae65-a754a4ae31cc', '022aa5fd-ef87-51f5-a30f-eb472115b929', 'D', 'Rela berkorban untuk bangsa dan negara.', 0), ('72662fa2-0771-5979-abad-dab85e0eeed1', '022aa5fd-ef87-51f5-a30f-eb472115b929', 'E', 'Memiliki kemampuan awal bela negara.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('022aa5fd-ef87-51f5-a30f-eb472115b929', 'Lima nilai dasar bela negara tidak memuat ketundukan pada kelompok mayoritas.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('575fd329-e774-5ab0-90d9-109642a41e85', 'TWK-0009', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bela Negara', 'Menjaga keutuhan wilayah', 'sulit', 'Seorang dosen menemukan akun media sosial yang menyebarkan peta Indonesia dengan sebagian wilayah perbatasan diklaim sebagai milik negara lain. Unggahan itu banyak dibagikan mahasiswa. Tindakan bela negara yang paling tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('43059a65-7841-566c-b220-6f1b823c00e8', '575fd329-e774-5ab0-90d9-109642a41e85', 'A', 'Mengajak mahasiswa beramai-ramai menyerang akun tersebut dengan komentar kasar.', 0), ('c66a3fe3-0527-52c4-a861-be14733b3470', '575fd329-e774-5ab0-90d9-109642a41e85', 'B', 'Membiarkannya karena urusan perbatasan menjadi wewenang TNI.', 0), ('f3d734ae-471a-59bd-88b1-d67d02e5202f', '575fd329-e774-5ab0-90d9-109642a41e85', 'C', 'Membuat peta tandingan yang mengklaim wilayah negara tersebut.', 0), ('7482c958-f37e-5771-b2b6-ed770ef0ec92', '575fd329-e774-5ab0-90d9-109642a41e85', 'D', 'Meretas akun tersebut agar unggahannya terhapus.', 0), ('0fff0fc4-f4a7-53e9-879b-a7d3f7318282', '575fd329-e774-5ab0-90d9-109642a41e85', 'E', 'Melaporkan akun ke platform dan kementerian terkait, lalu mengedukasi mahasiswa tentang batas wilayah NKRI berdasarkan data resmi.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('575fd329-e774-5ab0-90d9-109642a41e85', 'Bela negara nonfisik dilakukan lewat jalur resmi dan edukasi, bukan tindakan melanggar hukum.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('210d8dcb-f06e-5679-8fe6-d5e254a18038', 'TWK-0010', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bela Negara', 'Kemampuan awal bela negara', 'sedang', 'Dalam sistem pertahanan semesta, warga negara yang secara sukarela mendaftar, dilatih, dan siap dimobilisasi untuk memperbesar serta memperkuat kekuatan komponen utama disebut ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('fee22da7-8268-5b50-8e5d-578c759f410b', '210d8dcb-f06e-5679-8fe6-d5e254a18038', 'A', 'Komponen utama', 0), ('eef8e063-2de4-5a1f-9418-c65e67f25dce', '210d8dcb-f06e-5679-8fe6-d5e254a18038', 'B', 'Komponen pendukung', 0), ('dae4b599-c44c-5321-83b5-e2a4d541e9cd', '210d8dcb-f06e-5679-8fe6-d5e254a18038', 'C', 'Komponen cadangan', 5), ('85e05d06-35f7-560a-aaa8-1561d2ad60e4', '210d8dcb-f06e-5679-8fe6-d5e254a18038', 'D', 'Rakyat terlatih', 0), ('29416053-4a6b-5d45-976e-c22e8e1ba9bf', '210d8dcb-f06e-5679-8fe6-d5e254a18038', 'E', 'Perlindungan masyarakat (Linmas)', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('210d8dcb-f06e-5679-8fe6-d5e254a18038', 'Komponen cadangan disiapkan untuk memperbesar dan memperkuat komponen utama (TNI).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('df628c94-b7d1-5a2e-a891-f59192c9e947', 'TWK-0011', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bela Negara', 'Ancaman terhadap kedaulatan', 'sulit', 'Pada Juni 2024 serangan *ransomware* terhadap Pusat Data Nasional Sementara melumpuhkan sejumlah layanan publik, termasuk layanan keimigrasian. Peristiwa tersebut termasuk jenis ancaman ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('784b4dc8-9bb3-52b9-939a-8e5b25e9162f', 'df628c94-b7d1-5a2e-a891-f59192c9e947', 'A', 'Militer, karena dilakukan secara terorganisasi.', 0), ('f37801a3-0e2a-5b09-9891-3b620310b06d', 'df628c94-b7d1-5a2e-a891-f59192c9e947', 'B', 'Nirmiliter berdimensi teknologi dan informasi.', 5), ('e86d8ee5-2391-525f-998d-3aa742664cf5', 'df628c94-b7d1-5a2e-a891-f59192c9e947', 'C', 'Militer berupa agresi oleh negara lain.', 0), ('b7c7fadc-5fc9-57a6-ad83-1c5e8565aba2', 'df628c94-b7d1-5a2e-a891-f59192c9e947', 'D', 'Nirmiliter berdimensi ideologi.', 0), ('273639af-5f90-5a3b-8845-76c191589a8b', 'df628c94-b7d1-5a2e-a891-f59192c9e947', 'E', 'Nirmiliter berdimensi sosial budaya.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('df628c94-b7d1-5a2e-a891-f59192c9e947', 'Serangan siber termasuk ancaman nirmiliter dimensi teknologi dan informasi.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('4bb0e46c-c129-5d07-a454-55ce04dd1024', 'TWK-0012', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bela Negara', 'Bela negara di lingkungan kerja', 'sedang', 'Bela negara bagi ASN dapat diwujudkan dalam pekerjaan sehari-hari tanpa harus mengangkat senjata. Tindakan berikut yang paling mencerminkan bela negara di lingkungan kerja ASN adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('c4b335ad-9ffc-56d5-be24-5cfd150d80d8', '4bb0e46c-c129-5d07-a454-55ce04dd1024', 'A', 'Menyelesaikan pekerjaan tepat waktu, menjaga kerahasiaan data negara, dan menolak gratifikasi.', 5), ('5b40e323-4e76-56d7-bf23-a04f1ce7e050', '4bb0e46c-c129-5d07-a454-55ce04dd1024', 'B', 'Mengikuti upacara bendera setiap tanggal 17.', 0), ('7746ccf7-890b-5add-aa0e-096e13e46666', '4bb0e46c-c129-5d07-a454-55ce04dd1024', 'C', 'Memasang foto presiden dan wakil presiden di ruang kerja.', 0), ('c847877f-2566-5a5a-a668-4b81134f6362', '4bb0e46c-c129-5d07-a454-55ce04dd1024', 'D', 'Mengikuti pelatihan dasar kemiliteran setiap tahun.', 0), ('2395b360-f374-5053-b774-9af7f9093944', '4bb0e46c-c129-5d07-a454-55ce04dd1024', 'E', 'Menghafal teks Pancasila dan Pembukaan UUD 1945.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('4bb0e46c-c129-5d07-a454-55ce04dd1024', 'Bagi ASN, bela negara tampak dari kinerja, menjaga rahasia negara, dan antikorupsi.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('df6b356e-1a12-5b65-9c9f-498e61f80a01', 'TWK-0013', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Integritas', 'Kejujuran', 'sedang', 'Seorang pejabat pengadaan menerima parsel bernilai jutaan rupiah dari rekanan beberapa hari setelah proses tender selesai. Tindakan yang paling sesuai dengan ketentuan gratifikasi adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('50b80a63-1267-53b1-bb0a-a3255c99f44b', 'df6b356e-1a12-5b65-9c9f-498e61f80a01', 'A', 'Menerimanya karena tender sudah selesai sehingga tidak memengaruhi keputusan.', 0), ('69b9f7d5-c2e4-5897-bfc5-1ddae47ae43a', 'df6b356e-1a12-5b65-9c9f-498e61f80a01', 'B', 'Membagikan isi parsel kepada seluruh staf agar tidak dinikmati sendiri.', 0), ('aaf8073f-e7b5-5faa-973f-6773f79a6f78', 'df6b356e-1a12-5b65-9c9f-498e61f80a01', 'C', 'Mengembalikan parsel secara diam-diam tanpa memberi tahu siapa pun.', 0), ('4cfe1fc5-e87b-5a1d-a1a6-c50993d41af3', 'df6b356e-1a12-5b65-9c9f-498e61f80a01', 'D', 'Melaporkannya kepada KPK paling lambat 30 hari kerja sejak diterima.', 5), ('a854db02-56f3-554d-b70d-48de46770108', 'df6b356e-1a12-5b65-9c9f-498e61f80a01', 'E', 'Menyimpannya terlebih dahulu sampai ada pemeriksaan dari inspektorat.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('df6b356e-1a12-5b65-9c9f-498e61f80a01', 'Gratifikasi wajib dilaporkan kepada KPK paling lambat 30 hari kerja (Pasal 12C UU Tipikor).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('a05bf30f-8fb2-5772-a5fc-6b6735b89107', 'TWK-0014', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Integritas', 'Konsistensi', 'sedang', 'Andi selalu menegur rekan kerjanya yang datang terlambat. Namun, Andi sendiri sering meninggalkan kantor sebelum jam kerja berakhir tanpa izin. Nilai integritas yang tidak tampak pada diri Andi adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('327c5f8c-e00c-50e3-be8c-8a0c4debfcc0', 'a05bf30f-8fb2-5772-a5fc-6b6735b89107', 'A', 'Konsistensi antara ucapan dan perbuatan.', 5), ('c38b7d98-2491-571a-af6b-564199b4c5fd', 'a05bf30f-8fb2-5772-a5fc-6b6735b89107', 'B', 'Ketangguhan menghadapi tekanan.', 0), ('80ac6f08-6b19-585b-bc8a-54bdd8ba0c26', 'a05bf30f-8fb2-5772-a5fc-6b6735b89107', 'C', 'Komitmen terhadap visi organisasi.', 0), ('d12a353a-fdda-5740-b7ec-050e1f4a5de6', 'a05bf30f-8fb2-5772-a5fc-6b6735b89107', 'D', 'Keberanian menyampaikan kebenaran.', 0), ('0c5ac4e8-82c5-541d-b95b-42a610ea37f2', 'a05bf30f-8fb2-5772-a5fc-6b6735b89107', 'E', 'Kepedulian terhadap rekan kerja.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('a05bf30f-8fb2-5772-a5fc-6b6735b89107', 'Andi tidak konsisten antara yang ia tuntut dari orang lain dan perilakunya.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('515ca1af-e5d8-5634-ab8d-01b36442cb35', 'TWK-0015', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Integritas', 'Keteguhan moral', 'sedang', 'Tim audit internal mendapat tekanan dari seorang pejabat agar temuan penyimpangan anggaran dihapus dari laporan, disertai ancaman mutasi. Sikap berintegritas yang paling tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('da232665-1ad1-59f5-92f4-812b70f13174', '515ca1af-e5d8-5634-ab8d-01b36442cb35', 'A', 'Menghapus temuan agar tim tidak dimutasi.', 0), ('daba0aec-8c38-5aa7-a953-8d1eec638d44', '515ca1af-e5d8-5634-ab8d-01b36442cb35', 'B', 'Melunakkan bahasa temuan sehingga tidak terlihat sebagai pelanggaran.', 0), ('9ac67265-66bc-5ecc-aea1-7a9399d04f71', '515ca1af-e5d8-5634-ab8d-01b36442cb35', 'C', 'Tetap menyusun laporan sesuai fakta dan melaporkan tekanan tersebut melalui *whistleblowing system*.', 5), ('e14fe59a-6075-59d7-b7ff-6b317f134f55', '515ca1af-e5d8-5634-ab8d-01b36442cb35', 'D', 'Menunda penyusunan laporan sampai pejabat tersebut pindah tugas.', 0), ('9b833b71-d5e2-5777-b499-ceb2fa4f569a', '515ca1af-e5d8-5634-ab8d-01b36442cb35', 'E', 'Mengundurkan diri dari tim audit agar tidak terlibat.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('515ca1af-e5d8-5634-ab8d-01b36442cb35', 'Integritas menuntut ketangguhan menghadapi tekanan dan pelaporan lewat saluran resmi.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 'TWK-0016', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Integritas', 'Kejujuran', 'sedang', 'Seorang pegawai menyadari ada kesalahan input data anggaran yang membuat unit kerjanya menerima kelebihan dana Rp50 juta. Belum ada pihak lain yang mengetahuinya. Tindakan yang mencerminkan kejujuran adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('120d559a-7dda-5f3f-8918-123a931a66a0', '706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 'A', 'Menggunakan kelebihan dana untuk kegiatan unit yang bermanfaat.', 0), ('1f133d09-e34b-5ce6-993e-46f4db5d738d', '706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 'B', 'Menunggu sampai kesalahan ditemukan oleh auditor.', 0), ('3c92c351-cd41-51b5-8e9c-b9d495ae4ecd', '706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 'C', 'Memindahkan dana tersebut ke pos anggaran lain agar tidak terdeteksi.', 0), ('85002167-cc7d-5e5b-ab8b-56e98a644a87', '706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 'D', 'Memberi tahu rekan dekat saja agar ada saksi.', 0), ('d64d694f-7278-5dd2-ad36-deeff15ca510', '706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 'E', 'Segera melaporkan kesalahan kepada atasan dan mengoreksi data sesuai prosedur.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 'Kejujuran berarti mengakui dan mengoreksi kesalahan meski tidak ada yang tahu.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('333567e1-2808-53c6-9bb8-bf56c12d9e6d', 'TWK-0017', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Integritas', 'Tanggung jawab', 'sedang', 'Seorang anggota panitia seleksi pegawai mendapati adik kandungnya terdaftar sebagai peserta seleksi di instansinya. Tindakan yang paling sesuai dengan prinsip integritas adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('4c3b7645-0d7d-54f8-8e83-6dd3ce8f7672', '333567e1-2808-53c6-9bb8-bf56c12d9e6d', 'A', 'Tetap menilai karena yakin dapat bersikap objektif.', 0), ('d589187b-bc0a-53fb-8ce3-cb08e31ff61a', '333567e1-2808-53c6-9bb8-bf56c12d9e6d', 'B', 'Menyatakan adanya konflik kepentingan dan mundur dari penilaian peserta tersebut.', 5), ('83d88dd6-ac6f-5f36-8597-cd0600db5880', '333567e1-2808-53c6-9bb8-bf56c12d9e6d', 'C', 'Meminta adiknya mengundurkan diri dari seleksi.', 0), ('cb7dd464-2abd-5ac2-b55b-f6183c5c07d5', '333567e1-2808-53c6-9bb8-bf56c12d9e6d', 'D', 'Merahasiakan hubungan keluarga agar tidak menimbulkan prasangka.', 0), ('0da28b64-6136-556d-9844-e05b2932dec8', '333567e1-2808-53c6-9bb8-bf56c12d9e6d', 'E', 'Memberikan nilai lebih rendah kepada adiknya agar terlihat adil.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('333567e1-2808-53c6-9bb8-bf56c12d9e6d', 'Konflik kepentingan wajib dinyatakan dan pejabat terkait mundur dari keputusan.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('0e751396-d806-5ac6-bbab-4a4624006f54', 'TWK-0018', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Integritas', 'Komitmen terhadap kepentingan negara', 'sedang', 'Nilai dasar ASN “BerAKHLAK” memiliki panduan perilaku masing-masing. Panduan perilaku “melaksanakan tugas dengan jujur, bertanggung jawab, cermat, disiplin, dan berintegritas tinggi” termasuk nilai ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('fbb6570d-a205-5af6-8f36-8f067b44bd69', '0e751396-d806-5ac6-bbab-4a4624006f54', 'A', 'Berorientasi Pelayanan', 0), ('935cb0a3-dadc-5b3a-a061-2adb34abe50b', '0e751396-d806-5ac6-bbab-4a4624006f54', 'B', 'Kompeten', 0), ('3d8ad3a5-6b60-5e35-8db7-a7c2c3851644', '0e751396-d806-5ac6-bbab-4a4624006f54', 'C', 'Loyal', 0), ('4b4abc08-d68c-5b9a-bc0c-bc2d8b9a29de', '0e751396-d806-5ac6-bbab-4a4624006f54', 'D', 'Akuntabel', 5), ('526de2f6-174f-582b-9b76-9522e034c5db', '0e751396-d806-5ac6-bbab-4a4624006f54', 'E', 'Harmonis', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('0e751396-d806-5ac6-bbab-4a4624006f54', 'Panduan perilaku tersebut milik nilai Akuntabel.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('76d37170-5f9f-57cb-bbd3-e76970a913b0', 'TWK-0019', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Empat Konsensus Kebangsaan', 'Pancasila', 'sedang', 'Musyawarah desa memutuskan pembangunan jalan yang melintasi sebagian lahan warga dengan ganti rugi yang layak. Seorang warga semula keberatan, tetapi akhirnya menerima dan melaksanakan keputusan tersebut dengan lapang dada. Sikap warga itu mencerminkan pengamalan Pancasila sila ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('af595228-02ab-5780-a836-da85e99723dd', '76d37170-5f9f-57cb-bbd3-e76970a913b0', 'A', 'Pertama', 0), ('2295b99d-d542-5ed9-8b34-06c66db85222', '76d37170-5f9f-57cb-bbd3-e76970a913b0', 'B', 'Kedua', 0), ('dedeaf45-6b5f-581b-91db-083889e5b911', '76d37170-5f9f-57cb-bbd3-e76970a913b0', 'C', 'Ketiga', 0), ('288df2d0-d0b5-5e45-9864-c0d196b17eca', '76d37170-5f9f-57cb-bbd3-e76970a913b0', 'D', 'Keempat', 5), ('c9f16842-81d8-54a9-bae3-ea0a2b62944f', '76d37170-5f9f-57cb-bbd3-e76970a913b0', 'E', 'Kelima', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('76d37170-5f9f-57cb-bbd3-e76970a913b0', 'Menerima hasil musyawarah dengan lapang dada adalah pengamalan sila keempat.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('32eab06c-9461-586e-96a4-cf06bbdc8d6e', 'TWK-0020', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Empat Konsensus Kebangsaan', 'Pancasila', 'sedang', 'Kedudukan Pancasila sebagai sumber segala sumber hukum negara secara tegas dinyatakan dalam ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('9f45fc38-1224-5b75-8c18-35eb08ed6350', '32eab06c-9461-586e-96a4-cf06bbdc8d6e', 'A', 'Undang-Undang Nomor 12 Tahun 2011 tentang Pembentukan Peraturan Perundang-undangan.', 5), ('8fa49830-7765-550b-9725-ea251b95244d', '32eab06c-9461-586e-96a4-cf06bbdc8d6e', 'B', 'Ketetapan MPR Nomor II/MPR/1978 tentang P4.', 0), ('254d63f1-3b51-508d-82f4-d62827295996', '32eab06c-9461-586e-96a4-cf06bbdc8d6e', 'C', 'Undang-Undang Nomor 24 Tahun 2009 tentang Bendera, Bahasa, dan Lambang Negara.', 0), ('cffda1a4-46bd-5124-9192-c48b278f76d6', '32eab06c-9461-586e-96a4-cf06bbdc8d6e', 'D', 'Keputusan Presiden Nomor 24 Tahun 2016 tentang Hari Lahir Pancasila.', 0), ('a295ab92-3f32-5601-9f50-a29e5358ba39', '32eab06c-9461-586e-96a4-cf06bbdc8d6e', 'E', 'Undang-Undang Nomor 20 Tahun 2023 tentang Aparatur Sipil Negara.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('32eab06c-9461-586e-96a4-cf06bbdc8d6e', 'Pasal 2 UU No. 12 Tahun 2011 menegaskan Pancasila sebagai sumber segala sumber hukum.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('93d40cf4-516e-57df-a5e3-96d2afa0a503', 'TWK-0021', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Empat Konsensus Kebangsaan', 'UUD NRI Tahun 1945', 'mudah', 'Tuntutan reformasi mendorong perubahan UUD 1945 agar penyelenggaraan negara lebih demokratis. Perubahan (amandemen) UUD 1945 dilakukan empat kali, yaitu pada tahun ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('f452f880-7ab8-569e-ad34-23afda3095f2', '93d40cf4-516e-57df-a5e3-96d2afa0a503', 'A', '1998, 1999, 2000, dan 2001', 0), ('bc26c668-0813-5d52-b229-b32f61484240', '93d40cf4-516e-57df-a5e3-96d2afa0a503', 'B', '1999, 2001, 2002, dan 2003', 0), ('fae3e183-38ee-513a-b81d-dd3909ed5852', '93d40cf4-516e-57df-a5e3-96d2afa0a503', 'C', '2000, 2001, 2002, dan 2003', 0), ('14f1be11-e95f-57ba-86cb-7c28d35fd548', '93d40cf4-516e-57df-a5e3-96d2afa0a503', 'D', '1998, 2000, 2001, dan 2002', 0), ('94c4a370-4335-50dc-82c8-7734e18b6b04', '93d40cf4-516e-57df-a5e3-96d2afa0a503', 'E', '1999, 2000, 2001, dan 2002', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('93d40cf4-516e-57df-a5e3-96d2afa0a503', 'Amandemen dilakukan pada Sidang MPR 1999, 2000, 2001, dan 2002.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('8b0a2999-529a-5867-bf9f-ee56d7d13376', 'TWK-0022', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Empat Konsensus Kebangsaan', 'UUD NRI Tahun 1945', 'sulit', 'Jenis dan hierarki peraturan perundang-undangan menurut Pasal 7 UU Nomor 12 Tahun 2011 dari yang tertinggi adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('49500f8a-03ca-5b84-accf-bf2c8ca8cc9d', '8b0a2999-529a-5867-bf9f-ee56d7d13376', 'A', 'UUD 1945 – UU/Perppu – Ketetapan MPR – PP – Perpres – Perda Provinsi – Perda Kabupaten/Kota', 0), ('06af53dd-0391-5866-b4ff-afe3204b08c0', '8b0a2999-529a-5867-bf9f-ee56d7d13376', 'B', 'UUD 1945 – Ketetapan MPR – UU/Perppu – PP – Perpres – Perda Provinsi – Perda Kabupaten/Kota', 5), ('8dbc8fa6-d868-5c28-9317-f6ec86a81642', '8b0a2999-529a-5867-bf9f-ee56d7d13376', 'C', 'UUD 1945 – Ketetapan MPR – PP – UU/Perppu – Perpres – Perda Provinsi – Perda Kabupaten/Kota', 0), ('7d03cdbf-62ca-545e-be55-586eec0ffa07', '8b0a2999-529a-5867-bf9f-ee56d7d13376', 'D', 'Pancasila – UUD 1945 – UU/Perppu – Perpres – PP – Perda Provinsi – Perda Kabupaten/Kota', 0), ('6f9e4d21-06ba-508d-b35e-5eb304fdcfe7', '8b0a2999-529a-5867-bf9f-ee56d7d13376', 'E', 'UUD 1945 – Ketetapan MPR – UU/Perppu – Perpres – PP – Perda Kabupaten/Kota – Perda Provinsi', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('8b0a2999-529a-5867-bf9f-ee56d7d13376', 'Urutan Pasal 7 ayat (1) UU No. 12 Tahun 2011: UUD, Tap MPR, UU/Perppu, PP, Perpres, Perda Provinsi, Perda Kabupaten/Kota.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('26188dd3-0c14-567d-9318-5d56ebfa1e99', 'TWK-0023', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Empat Konsensus Kebangsaan', 'NKRI', 'sedang', 'Dalam perubahan UUD 1945, MPR menyepakati beberapa hal yang tidak diubah. Ketentuan bahwa bentuk Negara Kesatuan Republik Indonesia tidak dapat dilakukan perubahan tercantum dalam ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('519c63ad-cbdf-5d3b-bd92-eb7d08828ca0', '26188dd3-0c14-567d-9318-5d56ebfa1e99', 'A', 'Pasal 1 ayat (1)', 0), ('b6c6a58e-ffb5-5e25-af95-c3d46f800b95', '26188dd3-0c14-567d-9318-5d56ebfa1e99', 'B', 'Pasal 18 ayat (1)', 0), ('aac8d8e1-5ef7-5ddf-98e9-8475e0987ed9', '26188dd3-0c14-567d-9318-5d56ebfa1e99', 'C', 'Pasal 37 ayat (5)', 5), ('a1afdb29-9c42-5106-8ef5-47c915e4d9e2', '26188dd3-0c14-567d-9318-5d56ebfa1e99', 'D', 'Pasal 25A', 0), ('f872d9f7-be2c-5d34-ae3f-afe6c059fee9', '26188dd3-0c14-567d-9318-5d56ebfa1e99', 'E', 'Pasal 36A', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('26188dd3-0c14-567d-9318-5d56ebfa1e99', 'Pasal 37 ayat (5) menyatakan bentuk NKRI tidak dapat diubah.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 'TWK-0024', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Empat Konsensus Kebangsaan', 'Bhinneka Tunggal Ika', 'mudah', 'Semboyan Bhinneka Tunggal Ika yang tertulis pada lambang negara Garuda Pancasila diambil dari kitab ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('809734ae-9160-5504-9ffb-ca9764fab815', '6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 'A', 'Negarakertagama karya Mpu Prapanca', 0), ('fb400292-c050-5b16-8329-cbf6d1603aae', '6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 'B', 'Sutasoma karya Mpu Tantular', 5), ('f6d07e6f-1915-5875-8469-c5a3f49b65bb', '6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 'C', 'Arjunawiwaha karya Mpu Kanwa', 0), ('c1d13e09-370e-5b9a-8b82-97fabd6c2f4a', '6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 'D', 'Pararaton karya pujangga Majapahit', 0), ('f8cc6a70-dd62-562a-bc4c-627ba1e96c89', '6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 'E', 'Bharatayuddha karya Mpu Sedah dan Mpu Panuluh', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 'Semboyan berasal dari kitab Sutasoma karya Mpu Tantular (Majapahit).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 'TWK-0025', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Empat Konsensus Kebangsaan', 'NKRI', 'sedang', 'Sebelum 1957, wilayah laut Indonesia hanya diukur 3 mil dari garis pantai setiap pulau sehingga terdapat laut bebas di antara pulau-pulau. Deklarasi Djuanda 13 Desember 1957 sangat penting bagi keutuhan NKRI karena ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('7d0fe663-8796-5d6a-aecd-24e72df69d42', 'a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 'A', 'Menetapkan batas wilayah udara Indonesia secara internasional.', 0), ('7ad0299f-be3f-5b13-a2b4-3f2119ff905d', 'a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 'B', 'Menyatakan Indonesia keluar dari perjanjian dengan Belanda.', 0), ('cd24674a-fd4e-5eb0-87f3-46ae38aa3b8a', 'a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 'C', 'Mengakhiri sengketa perbatasan darat dengan negara tetangga.', 0), ('dd87da14-ad98-513b-8164-370c9ba768bb', 'a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 'D', 'Menetapkan zona ekonomi eksklusif selebar 200 mil laut.', 0), ('2f6b6e24-745c-532c-b662-415f91c1207f', 'a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 'E', 'Menyatakan laut di antara dan di sekitar pulau-pulau sebagai bagian wilayah Indonesia sehingga menjadi satu kesatuan.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 'Deklarasi Djuanda melahirkan konsep negara kepulauan, kemudian diakui dalam UNCLOS 1982.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('2e7a0533-092a-5671-92e9-29568aed879d', 'TWK-0026', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bahasa Indonesia', 'Kedudukan bahasa Indonesia', 'sedang', 'Bahasa Indonesia memiliki dua kedudukan penting, yaitu sebagai bahasa negara dan bahasa persatuan. Dasar kedudukan tersebut secara berturut-turut adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('12bd1bc7-d8f2-57cb-883e-d06442c255c1', '2e7a0533-092a-5671-92e9-29568aed879d', 'A', 'Sumpah Pemuda 1928 dan Pasal 36 UUD 1945', 0), ('330088fc-8b95-5b20-9b69-0298aa15efbf', '2e7a0533-092a-5671-92e9-29568aed879d', 'B', 'Pasal 32 UUD 1945 dan Kongres Bahasa Indonesia I 1938', 0), ('ac5d78b0-f044-5e3a-84c6-8d24f312dfdd', '2e7a0533-092a-5671-92e9-29568aed879d', 'C', 'Pasal 36 UUD 1945 dan Sumpah Pemuda 1928', 5), ('3f92d68a-1845-5963-a366-e469c3f5278a', '2e7a0533-092a-5671-92e9-29568aed879d', 'D', 'UU Nomor 24 Tahun 2009 dan Pasal 32 UUD 1945', 0), ('9d3cd0c6-0a21-5bfd-80be-edf9188d8a0d', '2e7a0533-092a-5671-92e9-29568aed879d', 'E', 'Proklamasi Kemerdekaan 1945 dan Sumpah Pemuda 1928', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('2e7a0533-092a-5671-92e9-29568aed879d', 'Bahasa negara: Pasal 36 UUD 1945; bahasa persatuan: ikrar Sumpah Pemuda 1928.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('80822cc9-8e96-54ac-953a-86b008615f6e', 'TWK-0027', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bahasa Indonesia', 'Penggunaan bahasa Indonesia', 'sedang', 'Sebuah pengembang menamai kompleks perumahan barunya “Green Valley Residence”. Berdasarkan UU Nomor 24 Tahun 2009, penamaan tersebut ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('015ca8fc-6ee0-5454-be09-ec7fbb5e66ee', '80822cc9-8e96-54ac-953a-86b008615f6e', 'A', 'Diperbolehkan karena perumahan merupakan milik swasta.', 0), ('e2a94e9f-3025-5444-8313-1aca37ded205', '80822cc9-8e96-54ac-953a-86b008615f6e', 'B', 'Diperbolehkan asalkan ditulis lebih kecil daripada nama dalam bahasa daerah.', 0), ('64af8ba6-241b-59b5-8563-29ab90089d36', '80822cc9-8e96-54ac-953a-86b008615f6e', 'C', 'Diperbolehkan karena nama asing lebih menarik bagi pembeli.', 0), ('ccd960b4-652b-5e5c-a3a8-463a8b2927fa', '80822cc9-8e96-54ac-953a-86b008615f6e', 'D', 'Wajib menggunakan bahasa Indonesia; bahasa asing hanya boleh dipakai jika bernilai sejarah, budaya, adat istiadat, atau keagamaan.', 5), ('39067cc8-bd27-5af3-926f-ce9d4b133981', '80822cc9-8e96-54ac-953a-86b008615f6e', 'E', 'Wajib menggunakan bahasa daerah setempat sebagai bentuk pelestarian budaya.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('80822cc9-8e96-54ac-953a-86b008615f6e', 'Pasal 36 UU No. 24 Tahun 2009 mewajibkan bahasa Indonesia untuk nama kawasan permukiman.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 'TWK-0028', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bahasa Indonesia', 'Kalimat efektif', 'sedang', 'Kalimat berikut yang paling efektif adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('e6d5c022-cb4b-5b1b-a623-4f6e97deba54', '2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 'A', 'Para hadirin-hadirin dimohon untuk berdiri.', 0), ('d6e7e8ea-baf7-5739-ba51-8fea0198d937', '2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 'B', 'Berdasarkan hasil rapat memutuskan bahwa kegiatan ditunda.', 0), ('88a686e6-75e9-5a1a-9d48-b5f67b616bb3', '2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 'C', 'Kepada seluruh peserta diharapkan hadir tepat waktu.', 0), ('1cc88a17-ec5f-51c3-a727-ee650ee00872', '2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 'D', 'Agar supaya pelayanan lebih cepat, sistem antrean diperbarui.', 0), ('5ab0cd1c-fc43-5c86-a917-d4d09242e8d5', '2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 'E', 'Panitia menunda kegiatan berdasarkan hasil rapat.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 'Opsi lain mengandung pleonasme (A, D) atau tidak bersubjek (B, C).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 'TWK-0029', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bahasa Indonesia', 'Ejaan', 'sedang', 'Kalimat yang penulisannya sesuai dengan Ejaan Bahasa Indonesia yang Disempurnakan (EYD) adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('a4aba83f-1f98-50ce-9ed1-0529a0e9f2ac', 'ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 'A', 'Ia di tugaskan ke Kabupaten Sleman bulan depan.', 0), ('fc60c0a0-01b0-5781-8eef-ec72aa65700a', 'ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 'B', 'Para pegawai mengikuti apel pagi di halaman kantor.', 5), ('61367369-59f7-5f8c-8cd2-864b85aac413', 'ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 'C', 'Kantor kami terletak disebelah balai kota.', 0), ('da71acb2-7e1c-57e3-a092-3f228c7ebe00', 'ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 'D', 'Surat itu sudah di kirimkan kemarin sore.', 0), ('11bb7234-451c-5ab5-a3d7-a2b05f0c572d', 'ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 'E', 'Kami menunggu diluar gedung sejak pagi.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 'Imbuhan *di-* ditulis serangkai (ditugaskan, dikirimkan), preposisi *di* ditulis terpisah (di sebelah, di luar).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('10bfa2a9-0f79-5056-a945-75c60db771f5', 'TWK-0030', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TWK', 'Bahasa Indonesia', 'Kata baku', 'mudah', 'Kelompok kata berikut yang seluruhnya baku adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('33684852-7809-5de6-b2e3-fcc5bbc67d6f', '10bfa2a9-0f79-5056-a945-75c60db771f5', 'A', 'analisis, kualitas, praktik, jadwal', 5), ('60280efb-83a4-51ce-aa4f-b7c6478f6388', '10bfa2a9-0f79-5056-a945-75c60db771f5', 'B', 'analisa, kwalitas, praktek, jadual', 0), ('06fdb5de-2fa9-51aa-be74-621f0d0189fa', '10bfa2a9-0f79-5056-a945-75c60db771f5', 'C', 'analisis, kwalitas, praktik, jadual', 0), ('0d9cfeb4-2ac2-5530-ad9d-461825397538', '10bfa2a9-0f79-5056-a945-75c60db771f5', 'D', 'analisa, kualitas, praktek, jadwal', 0), ('7961fae6-525d-5995-b669-6273d21fb639', '10bfa2a9-0f79-5056-a945-75c60db771f5', 'E', 'analisis, kualitas, praktek, jadwal', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('10bfa2a9-0f79-5056-a945-75c60db771f5', 'Bentuk baku: analisis, kualitas, praktik, jadwal.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('fb636460-8dfb-5409-b10e-186283f6bdd2', 'TIU-0001', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Penalaran Induktif', 'sedang', 'Data lima tahun terakhir di 40 kantor kecamatan menunjukkan bahwa setelah menerapkan antrean daring, rata-rata waktu tunggu warga turun 30–40%. Kantor Kecamatan Sukamaju yang karakteristiknya serupa akan menerapkan antrean daring bulan depan. Perkiraan yang paling mungkin benar adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('911f3fb1-dc49-55f2-bd2b-56870e26bb01', 'fb636460-8dfb-5409-b10e-186283f6bdd2', 'A', 'Waktu tunggu di Kecamatan Sukamaju pasti turun tepat 40%.', 0), ('f5ef9697-cab3-51d0-88a2-c6796c17f35c', 'fb636460-8dfb-5409-b10e-186283f6bdd2', 'B', 'Waktu tunggu di Kecamatan Sukamaju kemungkinan besar akan turun.', 5), ('4418ab68-b67b-5524-a05d-ecea621dfc60', 'fb636460-8dfb-5409-b10e-186283f6bdd2', 'C', 'Waktu tunggu di Kecamatan Sukamaju akan naik karena warga belum terbiasa.', 0), ('4e14d16a-6491-5779-b4c6-015a39f14254', 'fb636460-8dfb-5409-b10e-186283f6bdd2', 'D', 'Antrean daring tidak berpengaruh terhadap waktu tunggu.', 0), ('3ede495a-5996-5633-8d7b-1057066b5b6a', 'fb636460-8dfb-5409-b10e-186283f6bdd2', 'E', 'Semua kantor kecamatan di Indonesia sudah menerapkan antrean daring.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('fb636460-8dfb-5409-b10e-186283f6bdd2', 'Pola konsisten pada 40 kantor serupa mendukung perkiraan bahwa waktu tunggu kemungkinan turun; kepastian angka tepat (A) tidak dapat disimpulkan secara induktif.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 'TIU-0002', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Penalaran Induktif', 'sedang', 'Survei di 25 puskesmas menunjukkan bahwa puskesmas yang membuka layanan sore hari mencatat kunjungan pasien usia kerja dua kali lebih banyak daripada puskesmas yang hanya buka pagi, sedangkan kunjungan pasien lansia relatif sama. Generalisasi yang paling tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('f7fb3402-ed3c-5ae0-8c06-629e3dab67df', 'b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 'A', 'Layanan sore hari meningkatkan kunjungan pasien lansia.', 0), ('c7e21cb3-f6b9-5aa4-bd4d-79dabd2c94ea', 'b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 'B', 'Pasien usia kerja tidak membutuhkan layanan kesehatan.', 0), ('7aa171f3-ee6d-5267-a3b2-5cd77c4f2cdc', 'b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 'C', 'Semua puskesmas wajib buka 24 jam.', 0), ('5761a30c-faf0-5133-9284-201875a14561', 'b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 'D', 'Layanan sore hari cenderung memperluas akses bagi pasien usia kerja.', 5), ('9eaf845d-1faa-5c77-8556-503211b0a66e', 'b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 'E', 'Puskesmas yang buka pagi memiliki kualitas layanan lebih rendah.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 'Data hanya menunjukkan perbedaan pada pasien usia kerja, sehingga generalisasi yang didukung data adalah layanan sore memperluas akses kelompok tersebut.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('1e7289ab-d436-5363-8ad4-32e00ffe40f0', 'TIU-0003', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Penalaran Induktif', 'mudah', 'Selama lima tahun terakhir, penjualan payung dan jas hujan di sebuah toko selalu meningkat tajam setiap November–Februari dan menurun pada Juni–Agustus. Penjelasan yang paling mungkin atas pola tersebut adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('13bf2409-8806-561f-9135-16fd2e39dc68', '1e7289ab-d436-5363-8ad4-32e00ffe40f0', 'A', 'Pola penjualan mengikuti musim hujan dan musim kemarau.', 5), ('787c6ba3-d905-5bab-97ff-294d5147ba50', '1e7289ab-d436-5363-8ad4-32e00ffe40f0', 'B', 'Toko selalu memberikan diskon besar setiap November.', 0), ('fce406d5-ec77-57a4-9114-ff263148a41c', '1e7289ab-d436-5363-8ad4-32e00ffe40f0', 'C', 'Harga payung lebih murah pada akhir tahun.', 0), ('5358ac1c-e29a-502c-b877-5d532da5a331', '1e7289ab-d436-5363-8ad4-32e00ffe40f0', 'D', 'Pembeli lebih banyak menerima gaji pada akhir tahun.', 0), ('a85665a7-06b1-5570-84ce-24aae46417db', '1e7289ab-d436-5363-8ad4-32e00ffe40f0', 'E', 'Pemasok hanya mengirim barang pada November–Februari.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('1e7289ab-d436-5363-8ad4-32e00ffe40f0', 'Periode kenaikan bertepatan dengan musim hujan dan penurunan dengan musim kemarau; penjelasan lain tidak didukung informasi.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 'TIU-0004', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Penalaran Induktif', 'sedang', 'Persentase warga sebuah kabupaten yang mengurus administrasi kependudukan secara daring: 2021 = 20%, 2022 = 32%, 2023 = 45%, 2024 = 57%, 2025 = 70%. Jika tren tersebut berlanjut, perkiraan yang paling masuk akal untuk tahun 2026 adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('fb8f3991-caa4-5f3f-af7d-f80ba3378c00', '6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 'A', 'Sekitar 60%', 0), ('100e1548-c7db-5f8a-9d96-502ec3439431', '6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 'B', 'Tetap 70%', 0), ('f3ac1215-ea94-5307-9434-b37b175c07b9', '6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 'C', 'Sekitar 82%', 5), ('2e77bcf7-2f61-5b00-b993-134d4d5ba260', '6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 'D', 'Tepat 100%', 0), ('3e187f39-91b7-56f1-9354-2341264e0030', '6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 'E', 'Sekitar 95%', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 'Kenaikan rata-rata sekitar 12–13 poin per tahun, sehingga 70% + ±12 ≈ 82%.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('ef8036b4-6bde-53b3-b975-fabce8e29e49', 'TIU-0005', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Silogisme', 'mudah', 'Semua pegawai yang lulus pelatihan mendapatkan sertifikat. Sebagian pegawai bagian keuangan lulus pelatihan. Kesimpulan yang tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('cf4f01ec-0537-587b-b24c-d625789eb6a8', 'ef8036b4-6bde-53b3-b975-fabce8e29e49', 'A', 'Semua pegawai bagian keuangan mendapatkan sertifikat.', 0), ('425f698c-6929-5c72-85f1-bb1caa766029', 'ef8036b4-6bde-53b3-b975-fabce8e29e49', 'B', 'Sebagian pegawai bagian keuangan mendapatkan sertifikat.', 5), ('9eed5536-b3b7-5a58-a14a-da5589921a4d', 'ef8036b4-6bde-53b3-b975-fabce8e29e49', 'C', 'Sebagian pegawai yang mendapatkan sertifikat tidak lulus pelatihan.', 0), ('e4a4e5bc-dac6-53bc-b329-b450a95aafb7', 'ef8036b4-6bde-53b3-b975-fabce8e29e49', 'D', 'Semua yang mendapatkan sertifikat adalah pegawai bagian keuangan.', 0), ('ffa6955e-dace-5545-b227-37e43e271d79', 'ef8036b4-6bde-53b3-b975-fabce8e29e49', 'E', 'Tidak ada pegawai bagian keuangan yang mendapatkan sertifikat.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('ef8036b4-6bde-53b3-b975-fabce8e29e49', 'Semua lulus → sertifikat; sebagian keuangan lulus → sebagian keuangan bersertifikat.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 'TIU-0006', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Silogisme', 'mudah', 'Jika hujan turun, jalan di depan kantor menjadi licin. Pagi ini jalan di depan kantor tidak licin. Kesimpulan yang tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('d50fb4c8-d1bf-5a14-967e-9165fd8aafc5', '6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 'A', 'Pagi ini hujan turun.', 0), ('8ea4ec40-6a05-58fc-bc7f-5e2face480d4', '6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 'B', 'Pagi ini hujan turun, tetapi jalan sudah kering.', 0), ('384f4353-2aa2-5f2b-88d5-3fac3d74af8d', '6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 'C', 'Jalan licin bukan karena hujan.', 0), ('0de2ebd9-fd00-5670-a38d-aa248622165d', '6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 'D', 'Pagi ini hujan tidak turun.', 5), ('cd2b253f-331b-57a7-92bd-5fcc671d94f9', '6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 'E', 'Tidak dapat ditarik kesimpulan.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 'Modus tollens: p → q, \~q, maka \~p.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('85d0f354-ccce-5440-a79c-48f542ea1f58', 'TIU-0007', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Silogisme', 'sedang', 'Jika harga BBM naik, biaya transportasi naik. Jika biaya transportasi naik, harga barang naik. Bulan ini harga barang tidak naik. Kesimpulan yang tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('05ba512a-dd5c-5e95-9c83-4fd2b071d9fa', '85d0f354-ccce-5440-a79c-48f542ea1f58', 'A', 'Harga BBM naik, tetapi biaya transportasi tetap.', 0), ('e0ab50cf-3ec5-50da-ac2d-e758b113f278', '85d0f354-ccce-5440-a79c-48f542ea1f58', 'B', 'Biaya transportasi naik.', 0), ('e6cf84fa-af12-5b3f-be83-3ac63d7598c7', '85d0f354-ccce-5440-a79c-48f542ea1f58', 'C', 'Harga BBM tidak naik.', 5), ('ba1faaa3-a7a1-51be-8960-ff818aae4614', '85d0f354-ccce-5440-a79c-48f542ea1f58', 'D', 'Harga BBM naik.', 0), ('2b6ffb09-07ec-5b32-8af4-a4ee01b4a2bb', '85d0f354-ccce-5440-a79c-48f542ea1f58', 'E', 'Harga barang naik jika harga BBM tidak naik.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('85d0f354-ccce-5440-a79c-48f542ea1f58', 'Silogisme menghasilkan BBM naik → harga barang naik; harga barang tidak naik, maka BBM tidak naik.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('a3f22671-3122-5a71-a413-6821921c3644', 'TIU-0008', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Silogisme', 'sedang', 'Semua atlet rajin berlatih. Tidak ada orang yang rajin berlatih yang mudah menyerah. Kesimpulan yang tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('0cd18632-4dc8-5c92-acbe-62c82e422db3', 'a3f22671-3122-5a71-a413-6821921c3644', 'A', 'Semua yang tidak mudah menyerah adalah atlet.', 0), ('b8d7e14d-de3e-561a-8911-d1b7242633db', 'a3f22671-3122-5a71-a413-6821921c3644', 'B', 'Sebagian atlet mudah menyerah.', 0), ('6e9cf363-73cc-5255-94c7-c8952b4f3f92', 'a3f22671-3122-5a71-a413-6821921c3644', 'C', 'Semua yang rajin berlatih adalah atlet.', 0), ('fe39e7ca-d7aa-5590-94f6-847814e37217', 'a3f22671-3122-5a71-a413-6821921c3644', 'D', 'Sebagian yang mudah menyerah adalah atlet.', 0), ('575efeb1-a9a1-5747-bbf0-51e2e4314e86', 'a3f22671-3122-5a71-a413-6821921c3644', 'E', 'Tidak ada atlet yang mudah menyerah.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('a3f22671-3122-5a71-a413-6821921c3644', 'Atlet → rajin berlatih → tidak mudah menyerah.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('6eb5e46e-e168-57a6-9ed8-37b419ea4185', 'TIU-0009', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Analitis', 'sedang', 'Lima pegawai, yaitu P, Q, R, S, dan T, duduk berjajar dari kiri ke kanan dengan ketentuan berikut.

1. R duduk tepat di tengah.
2. P duduk tepat di sebelah kanan R.
3. T tidak duduk di ujung.
4. S duduk di sebelah kiri Q.

Pegawai yang duduk di ujung kanan adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('c7b75859-c5e8-5282-8746-6702494df828', '6eb5e46e-e168-57a6-9ed8-37b419ea4185', 'A', 'P', 0), ('c45df4bd-afaa-50b5-ac95-fbcd62d71ae3', '6eb5e46e-e168-57a6-9ed8-37b419ea4185', 'B', 'Q', 5), ('ddc4d5b3-769d-54c2-a4a3-15c67688af70', '6eb5e46e-e168-57a6-9ed8-37b419ea4185', 'C', 'R', 0), ('8bf44c0d-4867-5ab1-9ecc-2d5c4118e112', '6eb5e46e-e168-57a6-9ed8-37b419ea4185', 'D', 'S', 0), ('6405d6d0-79f5-514e-93a8-721212267b0f', '6eb5e46e-e168-57a6-9ed8-37b419ea4185', 'E', 'T', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('6eb5e46e-e168-57a6-9ed8-37b419ea4185', 'Urutan: S, T, R, P, Q.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('19f82214-3618-5514-b2d0-25bdef373a43', 'TIU-0010', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Analitis', 'mudah', 'Ani lebih tinggi daripada Budi. Citra lebih pendek daripada Budi. Dewi lebih tinggi daripada Ani. Eko lebih tinggi daripada Citra, tetapi lebih pendek daripada Budi. Orang yang tubuhnya paling pendek kedua adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('9b7f225a-4b4e-560d-88b1-332c9fbd6d12', '19f82214-3618-5514-b2d0-25bdef373a43', 'A', 'Ani', 0), ('a60639f4-d93a-583c-9162-b823f61c2fd0', '19f82214-3618-5514-b2d0-25bdef373a43', 'B', 'Budi', 0), ('980dd33d-3990-5f52-9f3c-33b0b885c75d', '19f82214-3618-5514-b2d0-25bdef373a43', 'C', 'Citra', 0), ('68b54251-517b-5a5f-9035-9e9865f44535', '19f82214-3618-5514-b2d0-25bdef373a43', 'D', 'Eko', 5), ('8a0fb241-a9c8-5fc3-a507-4c7aa998255c', '19f82214-3618-5514-b2d0-25bdef373a43', 'E', 'Dewi', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('19f82214-3618-5514-b2d0-25bdef373a43', 'Urutan dari tertinggi: Dewi, Ani, Budi, Eko, Citra.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 'TIU-0011', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Analitis', 'sulit', 'Sebuah kantor mengadakan pelatihan selama lima hari (Senin–Jumat) untuk lima materi, yaitu K, L, M, N, dan O. Setiap hari hanya satu materi dengan ketentuan berikut.

1. Materi M dilaksanakan hari Rabu.
2. Materi K dilaksanakan sebelum materi L.
3. Materi N dilaksanakan sehari setelah materi M.
4. Materi O tidak dilaksanakan hari Senin.

Materi yang pasti dilaksanakan hari Senin adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('c5e32eb0-b9d3-5cb4-93bf-2802c55d4392', 'f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 'A', 'K', 5), ('c059bc60-01b0-54ca-ad94-1a59b5f1ab6e', 'f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 'B', 'L', 0), ('aa931e7e-f46c-53fa-a5a0-f548dfc79149', 'f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 'C', 'N', 0), ('27d0ddf3-7fd4-5a5b-baac-992b17864a88', 'f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 'D', 'O', 0), ('a36509b1-1b4e-58aa-a2fd-4206c139bd52', 'f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 'E', 'Tidak dapat ditentukan', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 'M Rabu, N Kamis; O Selasa atau Jumat; K sebelum L sehingga K selalu Senin.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('25c98d0f-4281-5c23-afa7-492218503ef9', 'TIU-0012', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Verbal', 'Analitis', 'sulit', 'Enam pegawai, yaitu A, B, C, D, E, dan F, dibagi menjadi dua kelompok yang masing-masing beranggotakan tiga orang dengan ketentuan berikut.

1. A dan B tidak boleh satu kelompok.
2. C harus satu kelompok dengan D.
3. E tidak boleh satu kelompok dengan C.

Jika A satu kelompok dengan E, anggota kelompok yang lain adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('7750c264-0d33-5270-814b-c25737af3807', '25c98d0f-4281-5c23-afa7-492218503ef9', 'A', 'B, C, dan F', 0), ('3e443575-f0ea-595b-88dd-b8e9246f2f29', '25c98d0f-4281-5c23-afa7-492218503ef9', 'B', 'B, D, dan F', 0), ('548ec68e-e5ba-551c-b761-31caa6fdbafb', '25c98d0f-4281-5c23-afa7-492218503ef9', 'C', 'C, D, dan F', 0), ('09acffc0-90e4-50e9-b866-cb71b691a2b4', '25c98d0f-4281-5c23-afa7-492218503ef9', 'D', 'B, E, dan F', 0), ('40f6042b-115c-582e-a6c4-dd423feb47ef', '25c98d0f-4281-5c23-afa7-492218503ef9', 'E', 'B, C, dan D', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('25c98d0f-4281-5c23-afa7-492218503ef9', 'Kelompok A–E harus berisi F (B, C, D tidak bisa), jadi kelompok lain B, C, D.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('7ca75a96-1a0d-549b-ad43-f6681424edb8', 'TIU-0013', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Berhitung', 'mudah', 'Hasil dari 25% × 480 + 0,75 × 160 − 3/8 × 64 adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('607ff77c-54cc-59d5-959f-86fbf151e40a', '7ca75a96-1a0d-549b-ad43-f6681424edb8', 'A', '196', 0), ('3a5b24e6-d262-5e89-b95e-36d417b037c9', '7ca75a96-1a0d-549b-ad43-f6681424edb8', 'B', '206', 0), ('9e81e6ad-e222-5f86-8a6a-1c976566204d', '7ca75a96-1a0d-549b-ad43-f6681424edb8', 'C', '216', 5), ('1e1357c5-5414-5e03-adc4-822eed814020', '7ca75a96-1a0d-549b-ad43-f6681424edb8', 'D', '226', 0), ('2204a061-ccee-5032-a654-41f915a54daa', '7ca75a96-1a0d-549b-ad43-f6681424edb8', 'E', '236', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('7ca75a96-1a0d-549b-ad43-f6681424edb8', '120 + 120 − 24 = 216.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('5990091a-b623-5cc0-9571-4e7b7d3cbe8e', 'TIU-0014', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Berhitung', 'sedang', 'Hasil dari √1.764 + 2,5² − 15 adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('2eb73423-97b7-5dc9-bf81-2c10985fe6b4', '5990091a-b623-5cc0-9571-4e7b7d3cbe8e', 'A', '31,25', 0), ('126046a0-84b1-5278-ac23-e34e56ee8136', '5990091a-b623-5cc0-9571-4e7b7d3cbe8e', 'B', '32,25', 0), ('1582822e-8432-5803-9b6f-033e4756da47', '5990091a-b623-5cc0-9571-4e7b7d3cbe8e', 'C', '32,75', 0), ('a1bb372a-d6c9-58cf-b9cc-fb42817bb805', '5990091a-b623-5cc0-9571-4e7b7d3cbe8e', 'D', '33,25', 5), ('aca1bc7b-0422-58bd-850a-d9d48fe805ed', '5990091a-b623-5cc0-9571-4e7b7d3cbe8e', 'E', '34,25', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('5990091a-b623-5cc0-9571-4e7b7d3cbe8e', '42 + 6,25 − 15 = 33,25.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('61abd1a7-fcd6-570b-8ed1-1b441bed18bf', 'TIU-0015', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Berhitung', 'sedang', 'Jika x = 0,125 dan y = 1/5, nilai dari (x + y) : (x × y) adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('2f3bab1a-6639-53b8-8c7a-6ae2a8ce85a2', '61abd1a7-fcd6-570b-8ed1-1b441bed18bf', 'A', '5', 0), ('5856be88-3d23-55ef-99c1-d4be83637f8c', '61abd1a7-fcd6-570b-8ed1-1b441bed18bf', 'B', '8', 0), ('22f299c8-2b8f-53f9-b88d-671abbe19f3d', '61abd1a7-fcd6-570b-8ed1-1b441bed18bf', 'C', '10', 0), ('79b521c8-e024-5e0b-bb4f-94ab38eaefd3', '61abd1a7-fcd6-570b-8ed1-1b441bed18bf', 'D', '12', 0), ('9dacf2d6-6a7c-50c2-866e-9c02495f0bc2', '61abd1a7-fcd6-570b-8ed1-1b441bed18bf', 'E', '13', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('61abd1a7-fcd6-570b-8ed1-1b441bed18bf', '0,325 : 0,025 = 13.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('ea861a5d-f50e-514d-8342-858d5c20248e', 'TIU-0016', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Berhitung', 'mudah', 'Nilai 3/4 dari 2/5 dari 1.200 adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('70029ac1-aa48-5313-b967-feb31f40694a', 'ea861a5d-f50e-514d-8342-858d5c20248e', 'A', '360', 5), ('683d871b-548a-5c1a-b855-543b7ac7babd', 'ea861a5d-f50e-514d-8342-858d5c20248e', 'B', '380', 0), ('473a55ef-b51c-52dd-a5d2-318fdf2beab5', 'ea861a5d-f50e-514d-8342-858d5c20248e', 'C', '400', 0), ('f35f752b-43da-54a2-9f0a-276c6e287623', 'ea861a5d-f50e-514d-8342-858d5c20248e', 'D', '420', 0), ('5a4b5afa-0867-5ed4-9d51-f09578f75ea5', 'ea861a5d-f50e-514d-8342-858d5c20248e', 'E', '450', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('ea861a5d-f50e-514d-8342-858d5c20248e', '2/5 × 1.200 = 480; 3/4 × 480 = 360.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('45043bdb-e002-5f35-a589-ecfeb93ac3ac', 'TIU-0017', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Soal Cerita', 'sulit', 'Rina mengendarai motor dari kota A ke kota B yang berjarak 120 km dengan kecepatan 60 km/jam, berangkat pukul 07.30. Budi berangkat dari kota B ke kota A pukul 08.00 dengan kecepatan 40 km/jam melalui jalan yang sama. Mereka akan berpapasan pada pukul ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('863b4779-4765-5de2-86ce-1416b28cd238', '45043bdb-e002-5f35-a589-ecfeb93ac3ac', 'A', '08.36', 0), ('cc5f46cb-3281-52a9-b5e9-a7ed7763803b', '45043bdb-e002-5f35-a589-ecfeb93ac3ac', 'B', '08.45', 0), ('02257554-58d2-560f-8d35-33907270d2a6', '45043bdb-e002-5f35-a589-ecfeb93ac3ac', 'C', '08.54', 5), ('c1cbd75a-a5ef-5d11-add3-4623e1dbf55f', '45043bdb-e002-5f35-a589-ecfeb93ac3ac', 'D', '09.00', 0), ('ca225baf-2e2e-56cf-b4a9-52cf6356eca7', '45043bdb-e002-5f35-a589-ecfeb93ac3ac', 'E', '09.12', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('45043bdb-e002-5f35-a589-ecfeb93ac3ac', 'Pukul 08.00 Rina sudah 30 km; sisa 90 km : 100 km/jam = 54 menit.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('46d7d044-aa0c-510e-9f45-a953682a2c48', 'TIU-0018', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Soal Cerita', 'sulit', 'Pegawai A dapat menyelesaikan pendataan arsip dalam 12 hari, sedangkan pegawai B dalam 18 hari. Mereka bekerja bersama selama 4 hari, lalu A dipindahtugaskan. Sisa pekerjaan diselesaikan B sendiri dalam waktu ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('22ad4eb0-9ae1-5a6f-bd31-27fdb759fb01', '46d7d044-aa0c-510e-9f45-a953682a2c48', 'A', '5 hari', 0), ('58ac315e-ff0e-5510-825a-c7a3c43ef05f', '46d7d044-aa0c-510e-9f45-a953682a2c48', 'B', '8 hari', 5), ('ac0225a1-fdbf-5822-a9c5-5525bad81016', '46d7d044-aa0c-510e-9f45-a953682a2c48', 'C', '9 hari', 0), ('b0cfaca8-5090-520c-b87b-ce9ee4d5fa84', '46d7d044-aa0c-510e-9f45-a953682a2c48', 'D', '10 hari', 0), ('5a3e3d82-2cc0-5ec5-92f0-bf6521a395de', '46d7d044-aa0c-510e-9f45-a953682a2c48', 'E', '12 hari', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('46d7d044-aa0c-510e-9f45-a953682a2c48', '4 hari bersama = 4 × 5/36 = 5/9; sisa 4/9 × 18 = 8 hari.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', 'TIU-0019', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Soal Cerita', 'mudah', 'Sebuah kemeja berharga Rp250.000 mendapat diskon 20%, kemudian diskon tambahan 10% dari harga setelah diskon pertama. Harga yang harus dibayar adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('bf37d131-e262-53e1-ab02-30d25f9bcbfa', '90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', 'A', 'Rp172.500', 0), ('e27dd45f-b021-5878-8db5-d8dd8ba58df1', '90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', 'B', 'Rp175.000', 0), ('2e42ac1b-5d36-58bf-be42-40218741e2f1', '90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', 'C', 'Rp177.500', 0), ('288220a7-919b-57ca-b7fd-7b96ca005fef', '90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', 'D', 'Rp180.000', 5), ('456093d5-a9b1-56c6-93c1-b726f1b0b133', '90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', 'E', 'Rp187.500', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', '250.000 × 0,8 × 0,9 = 180.000.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('23b01356-3dcd-58a3-b4e6-61aa43b34502', 'TIU-0020', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Soal Cerita', 'sedang', 'Usia ayah sekarang tiga kali usia anaknya. Sepuluh tahun lagi, usia ayah menjadi dua kali usia anaknya. Jumlah usia ayah dan anak saat ini adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('4b88ca6c-4d8e-51ed-9482-777143c39d2b', '23b01356-3dcd-58a3-b4e6-61aa43b34502', 'A', '40 tahun', 5), ('dc61656f-d951-55aa-8fa1-cda1c662fd82', '23b01356-3dcd-58a3-b4e6-61aa43b34502', 'B', '44 tahun', 0), ('660a7141-369d-5d28-b7bc-cd08a8d98186', '23b01356-3dcd-58a3-b4e6-61aa43b34502', 'C', '48 tahun', 0), ('625102aa-b1cc-5f85-86d6-6eaad5bf8593', '23b01356-3dcd-58a3-b4e6-61aa43b34502', 'D', '50 tahun', 0), ('43a1c8f4-3cf8-5e8f-9c54-08f85eb985ad', '23b01356-3dcd-58a3-b4e6-61aa43b34502', 'E', '52 tahun', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('23b01356-3dcd-58a3-b4e6-61aa43b34502', '3x + 10 = 2(x + 10) → x = 10; usia 30 + 10 = 40.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('ad3a4e9d-2399-58f9-9987-d6162235292e', 'TIU-0021', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Deret Angka', 'mudah', '3, 6, 11, 18, 27, ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('07626c82-6484-5916-a3a1-9bfe10a2a1b3', 'ad3a4e9d-2399-58f9-9987-d6162235292e', 'A', '36', 0), ('a0f7f3ae-c940-52d6-8900-97206a326dbe', 'ad3a4e9d-2399-58f9-9987-d6162235292e', 'B', '37', 0), ('c2b826f0-4291-5b65-9f31-b44f3557e97e', 'ad3a4e9d-2399-58f9-9987-d6162235292e', 'C', '38', 5), ('b3fb9d0e-23e9-5ab4-9e12-8c653baebad6', 'ad3a4e9d-2399-58f9-9987-d6162235292e', 'D', '39', 0), ('64d85f1a-6a76-5378-9547-7d1a6790157d', 'ad3a4e9d-2399-58f9-9987-d6162235292e', 'E', '40', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('ad3a4e9d-2399-58f9-9987-d6162235292e', 'Selisih 3, 5, 7, 9, 11 → 27 + 11 = 38.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('868890bd-40ca-5230-a56d-befc2283b61a', 'TIU-0022', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Deret Angka', 'sedang', '4, 8, 6, 12, 10, 20, 18, ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('6e11b087-db76-5d52-8977-2b0b21b53a5b', '868890bd-40ca-5230-a56d-befc2283b61a', 'A', '34', 0), ('6ba29748-f16c-520e-9c9a-51b6a65c8371', '868890bd-40ca-5230-a56d-befc2283b61a', 'B', '36', 5), ('958f1621-a36a-5917-ac8b-8f91ff148a8e', '868890bd-40ca-5230-a56d-befc2283b61a', 'C', '38', 0), ('4a799834-8d79-5ed5-a295-dc3e26778478', '868890bd-40ca-5230-a56d-befc2283b61a', 'D', '40', 0), ('11776f02-a410-544c-be93-17fa6d2e732c', '868890bd-40ca-5230-a56d-befc2283b61a', 'E', '22', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('868890bd-40ca-5230-a56d-befc2283b61a', 'Pola ×2, −2 bergantian → 18 × 2 = 36.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('ede6ded0-8623-5dcb-8b4f-f415c4218497', 'TIU-0023', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Deret Angka', 'sedang', '1, 2, 4, 7, 11, 16, ……, ……', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('1992c986-e029-5724-9c08-44af4066e503', 'ede6ded0-8623-5dcb-8b4f-f415c4218497', 'A', '21, 27', 0), ('5a87e9e4-a36c-5978-9dc0-934b87b16eae', 'ede6ded0-8623-5dcb-8b4f-f415c4218497', 'B', '22, 28', 0), ('9036e7d2-5534-5c3f-834c-6d20079fcc48', 'ede6ded0-8623-5dcb-8b4f-f415c4218497', 'C', '23, 30', 0), ('ac608230-ce6e-594b-8166-b339a401d088', 'ede6ded0-8623-5dcb-8b4f-f415c4218497', 'D', '21, 28', 0), ('ad5e9924-e402-5ffa-abe4-a5ce4df55de9', 'ede6ded0-8623-5dcb-8b4f-f415c4218497', 'E', '22, 29', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('ede6ded0-8623-5dcb-8b4f-f415c4218497', 'Selisih 1, 2, 3, 4, 5, 6, 7 → 22, 29.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 'TIU-0024', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Deret Angka', 'sulit', '2, 5, 14, 41, 122, ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('37a2c499-a518-5f16-b674-73643bc3db5a', '9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 'A', '362', 0), ('a16a20d9-1263-51e7-accd-15a4d3f7a522', '9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 'B', '363', 0), ('9be86d2a-0eaf-5361-b6b6-b78c74b250f8', '9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 'C', '364', 0), ('92cd4ff1-0411-5716-b132-ec15e5789393', '9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 'D', '365', 5), ('f2ee2e47-a9a0-501c-85e9-7a9ee43bc99a', '9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 'E', '366', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 'Pola ×3 − 1 → 122 × 3 − 1 = 365.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('8f3956e7-759e-5f08-98db-1225db2d45d0', 'TIU-0025', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Perbandingan Kuantitatif', 'sedang', 'P = 3/8 dari 240
Q = 45% dari 200

Hubungan yang tepat antara P dan Q adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('6ee2bf46-fd36-5289-80f3-6c5511c675f2', '8f3956e7-759e-5f08-98db-1225db2d45d0', 'A', 'P = Q', 5), ('a8e242c5-76b3-5673-9ce4-85d732455c7b', '8f3956e7-759e-5f08-98db-1225db2d45d0', 'B', 'P > Q', 0), ('64ce964d-b055-59d3-9319-ed9f51e09695', '8f3956e7-759e-5f08-98db-1225db2d45d0', 'C', 'P < Q', 0), ('599a7768-1ca2-56e5-b856-203ab8de9979', '8f3956e7-759e-5f08-98db-1225db2d45d0', 'D', 'P = 2Q', 0), ('a827b117-913b-5693-a2b3-17055d416634', '8f3956e7-759e-5f08-98db-1225db2d45d0', 'E', 'Hubungan P dan Q tidak dapat ditentukan', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('8f3956e7-759e-5f08-98db-1225db2d45d0', 'P = 3/8 × 240 = 90 dan Q = 0,45 × 200 = 90, sehingga P = Q.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('b2bbe037-1fc9-56ca-ad75-56510dea5a78', 'TIU-0026', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Perbandingan Kuantitatif', 'sulit', 'Diketahui x² = 49 dan y = 7.

Hubungan yang tepat antara x dan y adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('0d0935e1-a2c8-5cb7-a41d-80e325a321f3', 'b2bbe037-1fc9-56ca-ad75-56510dea5a78', 'A', 'x > y', 0), ('6b4ea490-2c82-5a22-bff2-41974033887d', 'b2bbe037-1fc9-56ca-ad75-56510dea5a78', 'B', 'x < y', 0), ('f1be2f00-b165-5bdb-9bc6-38a2ee4a255b', 'b2bbe037-1fc9-56ca-ad75-56510dea5a78', 'C', 'x = y', 0), ('064fa33e-4ebe-56a4-8fc6-91dd36fe9119', 'b2bbe037-1fc9-56ca-ad75-56510dea5a78', 'D', 'x = −y', 0), ('91582eed-506f-528c-9fc9-73abb4758b1b', 'b2bbe037-1fc9-56ca-ad75-56510dea5a78', 'E', 'Hubungan x dan y tidak dapat ditentukan', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('b2bbe037-1fc9-56ca-ad75-56510dea5a78', 'x² = 49 berarti x = 7 atau x = −7. Jika x = 7 maka x = y, jika x = −7 maka x < y. Karena tidak pasti, hubungannya tidak dapat ditentukan.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('c2ae4457-a8a7-5920-8af3-d373af016937', 'TIU-0027', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Numerik', 'Perbandingan Kuantitatif', 'sedang', 'Tiga toko menjual beras dengan kualitas sama:
- Toko A: Rp36.000 untuk 3 kg
- Toko B: Rp50.000 untuk 4 kg
- Toko C: Rp58.500 untuk 5 kg

Kesimpulan yang tepat adalah ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('6c5b6f53-169a-52b5-993a-b22f7ffe36f9', 'c2ae4457-a8a7-5920-8af3-d373af016937', 'A', 'Toko A paling murah per kilogram.', 0), ('69137670-9792-5f7b-ab5b-8e6e574fd200', 'c2ae4457-a8a7-5920-8af3-d373af016937', 'B', 'Toko B paling murah per kilogram.', 0), ('ff2943bc-12bb-51bc-82ff-9aab400e4c12', 'c2ae4457-a8a7-5920-8af3-d373af016937', 'C', 'Toko C paling murah dan Toko B paling mahal per kilogram.', 5), ('f8a7fa18-5376-58c5-a4d5-0c501b1d5377', 'c2ae4457-a8a7-5920-8af3-d373af016937', 'D', 'Harga per kilogram ketiga toko sama.', 0), ('d438fcb1-d876-53a0-880d-bd08c7fcc3a0', 'c2ae4457-a8a7-5920-8af3-d373af016937', 'E', 'Toko A paling mahal per kilogram.', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('c2ae4457-a8a7-5920-8af3-d373af016937', 'Harga per kg: A = Rp12.000, B = Rp12.500, C = Rp11.700. Jadi C paling murah dan B paling mahal.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('66896ecd-1c77-5a78-ab92-7fc25a2afa18', 'TIU-0028', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Figural', 'Analogi', 'sedang', 'Gambar 1 berhubungan dengan gambar 2. Dengan pola yang sama, gambar 3 berhubungan dengan gambar ………', '/soal/q28.png') on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('63a1f2a7-563e-5dbc-b121-422db5a85ae8', '66896ecd-1c77-5a78-ab92-7fc25a2afa18', 'A', 'Gambar A', 0), ('9b134aaa-92e9-5c07-bdc0-410241750334', '66896ecd-1c77-5a78-ab92-7fc25a2afa18', 'B', 'Gambar B', 0), ('31001c70-f2e2-5f4e-b5e7-ffa0b7eed20e', '66896ecd-1c77-5a78-ab92-7fc25a2afa18', 'C', 'Gambar C', 5), ('045c2f72-5ba7-52f9-83d0-aa42fafb5bc4', '66896ecd-1c77-5a78-ab92-7fc25a2afa18', 'D', 'Gambar D', 0), ('73edd33e-0d2d-54d7-951d-5e5b6ddabe03', '66896ecd-1c77-5a78-ab92-7fc25a2afa18', 'E', 'Gambar E', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('66896ecd-1c77-5a78-ab92-7fc25a2afa18', 'Gambar diputar 90° searah jarum jam.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('1898f600-9c77-58d7-9faf-de817577bbc0', 'TIU-0029', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Figural', 'Analogi', 'sedang', 'Gambar 1 berhubungan dengan gambar 2. Dengan pola yang sama, gambar 3 berhubungan dengan gambar ………', '/soal/q29.png') on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('643d9c32-04f3-5540-b0df-04796106f331', '1898f600-9c77-58d7-9faf-de817577bbc0', 'A', 'Gambar A', 5), ('7b969fea-cee6-51ff-845e-4321db059845', '1898f600-9c77-58d7-9faf-de817577bbc0', 'B', 'Gambar B', 0), ('ce81f84d-f551-582b-8035-3631fea37a0b', '1898f600-9c77-58d7-9faf-de817577bbc0', 'C', 'Gambar C', 0), ('663d9d97-884c-5ceb-98a6-772ea1a6c76e', '1898f600-9c77-58d7-9faf-de817577bbc0', 'D', 'Gambar D', 0), ('fb6164bc-3f6d-5a15-a8a3-14f8b78cf282', '1898f600-9c77-58d7-9faf-de817577bbc0', 'E', 'Gambar E', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('1898f600-9c77-58d7-9faf-de817577bbc0', 'Bangun luar dan bangun dalam bertukar posisi sekaligus bertukar warna.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('48c9a590-4243-5af9-99bc-ad3032614b1d', 'TIU-0030', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Figural', 'Analogi', 'mudah', 'Gambar 1 berhubungan dengan gambar 2. Dengan pola yang sama, gambar 3 berhubungan dengan gambar ………', '/soal/q30.png') on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('92487c7b-f9b3-554d-aa79-b1804e845294', '48c9a590-4243-5af9-99bc-ad3032614b1d', 'A', 'Gambar A', 0), ('729bb5f8-a114-5ff3-87ac-5746f199a293', '48c9a590-4243-5af9-99bc-ad3032614b1d', 'B', 'Gambar B', 0), ('8384d4f1-44f3-5620-a2a0-e3c27b469dac', '48c9a590-4243-5af9-99bc-ad3032614b1d', 'C', 'Gambar C', 0), ('27bf19d3-639b-52cf-97f4-82c3b43f44e6', '48c9a590-4243-5af9-99bc-ad3032614b1d', 'D', 'Gambar D', 5), ('1ee9ffac-c4d7-5525-ad7d-3b6cf611e9f1', '48c9a590-4243-5af9-99bc-ad3032614b1d', 'E', 'Gambar E', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('48c9a590-4243-5af9-99bc-ad3032614b1d', 'Jumlah sisi bertambah satu dan warna dibalik: segi lima hitam menjadi segi enam putih.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('e4a3cda5-015e-5f8c-a909-3c433ccf3865', 'TIU-0031', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Figural', 'Penalaran Matriks', 'mudah', 'Perhatikan matriks gambar berikut. Gambar yang tepat untuk mengisi kotak bertanda "?" adalah ………', '/soal/q31m.png') on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('bc598102-866a-5f29-994b-0ea2464584ad', 'e4a3cda5-015e-5f8c-a909-3c433ccf3865', 'A', 'Gambar A', 0), ('e3e12ced-0c8d-5459-a4ac-499b24b196a3', 'e4a3cda5-015e-5f8c-a909-3c433ccf3865', 'B', 'Gambar B', 5), ('d6fe611f-dc79-5605-ac61-4d884a31e653', 'e4a3cda5-015e-5f8c-a909-3c433ccf3865', 'C', 'Gambar C', 0), ('840d2ed7-65d9-593a-bb1f-c5c28666043d', 'e4a3cda5-015e-5f8c-a909-3c433ccf3865', 'D', 'Gambar D', 0), ('adcde00a-d883-5fc3-846d-16db84442502', 'e4a3cda5-015e-5f8c-a909-3c433ccf3865', 'E', 'Gambar E', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('e4a3cda5-015e-5f8c-a909-3c433ccf3865', 'Setiap baris berisi bangun yang sama dengan jumlah bertambah 1, 2, 3. Baris ketiga berisi segitiga, sehingga kotak kosong berisi tiga segitiga.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('cea24011-24b7-5da4-9247-9e8fb58b5616', 'TIU-0032', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Figural', 'Penalaran Matriks', 'sedang', 'Perhatikan matriks gambar berikut. Gambar yang tepat untuk mengisi kotak bertanda "?" adalah ………', '/soal/q32m.png') on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('7db520b2-b5c5-50e7-815c-1f450ba39543', 'cea24011-24b7-5da4-9247-9e8fb58b5616', 'A', 'Gambar A', 0), ('bd7d0b93-06e7-54c4-af53-20a5d18a86d2', 'cea24011-24b7-5da4-9247-9e8fb58b5616', 'B', 'Gambar B', 0), ('355bc78e-cc81-50b7-8f2f-df52404e43d9', 'cea24011-24b7-5da4-9247-9e8fb58b5616', 'C', 'Gambar C', 0), ('e2098c6e-bf28-5e78-895e-bc261e1d220c', 'cea24011-24b7-5da4-9247-9e8fb58b5616', 'D', 'Gambar D', 5), ('efd43395-1186-52e9-aa28-9e01d2352a60', 'cea24011-24b7-5da4-9247-9e8fb58b5616', 'E', 'Gambar E', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('cea24011-24b7-5da4-9247-9e8fb58b5616', 'Setiap baris memuat lingkaran, persegi, dan segitiga satu kali; warna ditentukan baris (putih, hitam, abu-abu). Baris ketiga belum memiliki persegi, jadi jawabannya persegi abu-abu.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('238928e9-7642-58c5-8336-e743e49f9a84', 'TIU-0033', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Figural', 'Penalaran Matriks', 'sulit', 'Perhatikan matriks gambar berikut. Gambar yang tepat untuk mengisi kotak bertanda "?" adalah ………', '/soal/q33m.png') on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('bbc9f3fb-239d-5692-8709-f21310b6a2ec', '238928e9-7642-58c5-8336-e743e49f9a84', 'A', 'Gambar A', 0), ('25efdeda-1975-58fa-b56d-d589ad36313b', '238928e9-7642-58c5-8336-e743e49f9a84', 'B', 'Gambar B', 0), ('e22b7cb8-371a-5d98-a3e1-82af67a1064d', '238928e9-7642-58c5-8336-e743e49f9a84', 'C', 'Gambar C', 0), ('60b05ba2-4f42-5b34-9157-252efe0af20d', '238928e9-7642-58c5-8336-e743e49f9a84', 'D', 'Gambar D', 0), ('8c7fc023-c92b-5ef2-bb66-819afcac176f', '238928e9-7642-58c5-8336-e743e49f9a84', 'E', 'Gambar E', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('238928e9-7642-58c5-8336-e743e49f9a84', 'Kolom ketiga merupakan gabungan (tumpukan) gambar kolom pertama dan kedua. Lingkaran digabung garis tegak menghasilkan lingkaran dengan garis tegak.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('324740eb-bb1f-537b-8774-a9927ff215d8', 'TIU-0034', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Figural', 'Serial', 'sedang', 'Lanjutan dari pola gambar berikut adalah ………', '/soal/q34.png') on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('236e5248-c8b7-501f-9b86-dac2d8e395b2', '324740eb-bb1f-537b-8774-a9927ff215d8', 'A', 'Gambar A', 5), ('47ad2761-ed7b-5104-8354-4c631f3f1e30', '324740eb-bb1f-537b-8774-a9927ff215d8', 'B', 'Gambar B', 0), ('faa7a24e-7e18-563f-b460-a0774a6e6702', '324740eb-bb1f-537b-8774-a9927ff215d8', 'C', 'Gambar C', 0), ('a6eb7de2-7ae4-591b-a5fd-693a5976f5e8', '324740eb-bb1f-537b-8774-a9927ff215d8', 'D', 'Gambar D', 0), ('45b97b8e-3b89-505a-b5c0-e343f41192b6', '324740eb-bb1f-537b-8774-a9927ff215d8', 'E', 'Gambar E', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('324740eb-bb1f-537b-8774-a9927ff215d8', 'Titik berpindah satu sudut searah jarum jam dan garis berputar 45°: titik di kiri atas, garis mendatar.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('20457ddc-16be-5337-8641-f87333a958a2', 'TIU-0035', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TIU', 'Kemampuan Figural', 'Serial', 'sedang', 'Lanjutan dari pola gambar berikut adalah ………', '/soal/q35.png') on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('d62e2d23-4e75-5375-aeab-83b004c0faae', '20457ddc-16be-5337-8641-f87333a958a2', 'A', 'Gambar A', 0), ('85dbdfb4-c055-5162-8bed-ec0be8ce6081', '20457ddc-16be-5337-8641-f87333a958a2', 'B', 'Gambar B', 0), ('a79131a3-1cb0-509e-a04c-948d10ac99c0', '20457ddc-16be-5337-8641-f87333a958a2', 'C', 'Gambar C', 5), ('abbdb2fe-6122-5cb8-9259-f9403f341c53', '20457ddc-16be-5337-8641-f87333a958a2', 'D', 'Gambar D', 0), ('d5bdcedf-f2f3-512b-90de-f712bd2e28d7', '20457ddc-16be-5337-8641-f87333a958a2', 'E', 'Gambar E', 0) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('20457ddc-16be-5337-8641-f87333a958a2', 'Panah berputar 45° searah jarum jam dengan warna hitam–putih bergantian: panah ke bawah berwarna hitam.') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 'TKP-0001', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Pelayanan Publik', 'Orientasi pelayanan', 'sedang', 'Anda petugas loket di kantor kependudukan. Sepuluh menit sebelum layanan tutup, datang seorang warga lansia dari desa yang jauh. Berkasnya kurang satu dokumen. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('13154fd5-1d41-53ea-9f02-dd417476fd12', 'fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 'A', 'Menolak berkasnya karena tidak lengkap dan layanan hampir tutup.', 1), ('c79c9ce5-7ca3-5cb6-9cea-8af8bda92fd4', 'fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 'B', 'Memeriksa berkas, menjelaskan dokumen yang kurang, dan menawarkan alternatif pengiriman susulan secara daring bila aturan memungkinkan.', 5), ('4d81ddce-802a-59ab-8cd8-f4cfe1c9109f', 'fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 'C', 'Meminta beliau datang lagi besok dengan berkas lengkap.', 3), ('80ee24c6-5bbe-5a4d-9538-722023952a1d', 'fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 'D', 'Menerima berkasnya agar beliau tidak kecewa walaupun belum lengkap.', 2), ('ef9e97f2-a236-5955-8acc-23f997f736cd', 'fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 'E', 'Menjelaskan dokumen yang kurang dan memberikan daftar persyaratan tertulis.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 3, D = 2, E = 4. Indikator yang diukur: orientasi pelayanan (Pelayanan Publik).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('e24ec56b-9b19-577b-a71f-63f0eff3947e', 'TKP-0002', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Pelayanan Publik', 'Respons cepat dan ramah', 'sedang', 'Seorang warga menulis komentar marah di akun media sosial instansi Anda karena layanan lambat. Sebagian tuduhannya tidak sesuai fakta. Sebagai admin media sosial, Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('745b6d23-3b25-574d-8d94-3aa68eeedd8f', 'e24ec56b-9b19-577b-a71f-63f0eff3947e', 'A', 'Menghapus komentar tersebut agar tidak merusak citra instansi.', 1), ('78bd9f23-c136-5ed1-8431-78f874f00f98', 'e24ec56b-9b19-577b-a71f-63f0eff3947e', 'B', 'Membalas dengan menjelaskan bahwa tuduhannya salah.', 2), ('7ce11d7b-629e-53af-b8a5-7c3a5724fe53', 'e24ec56b-9b19-577b-a71f-63f0eff3947e', 'C', 'Merespons dengan sopan, meminta maaf atas ketidaknyamanan, meminta data layanannya melalui pesan pribadi, lalu menindaklanjuti ke unit terkait.', 5), ('2d1d171f-bfd6-55f9-9738-d2127d08faaf', 'e24ec56b-9b19-577b-a71f-63f0eff3947e', 'D', 'Meneruskan keluhan tersebut kepada atasan untuk ditanggapi.', 3), ('b97b447c-4c27-5b88-8096-6756b2d190e3', 'e24ec56b-9b19-577b-a71f-63f0eff3947e', 'E', 'Menyampaikan permohonan maaf dan menjelaskan prosedur layanan secara umum.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('e24ec56b-9b19-577b-a71f-63f0eff3947e', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: respons cepat dan ramah (Pelayanan Publik).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('a2d132d3-add0-54e1-811b-6573aadf8c3e', 'TKP-0003', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Pelayanan Publik', 'Pelayanan tanpa pamrih', 'sedang', 'Anda bertugas di bagian pendaftaran rumah sakit daerah. Saat antrean panjang, seseorang yang mengaku kerabat pejabat meminta didahulukan. Kondisinya tidak darurat. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('22f8d4be-1230-584d-9165-99581daf4729', 'a2d132d3-add0-54e1-811b-6573aadf8c3e', 'A', 'Mendahulukannya agar tidak bermasalah dengan pejabat tersebut.', 1), ('c7e10db1-992f-549a-9838-1d41ee7d8ab3', 'a2d132d3-add0-54e1-811b-6573aadf8c3e', 'B', 'Memintanya menyampaikan permintaan itu kepada atasan saya.', 2), ('59da80c6-d0de-5645-8c8a-4b6b43740ec9', 'a2d132d3-add0-54e1-811b-6573aadf8c3e', 'C', 'Mengabaikan permintaannya dan melanjutkan pelayanan.', 3), ('12a5c72c-588e-5aaf-8e93-65e9092d20c3', 'a2d132d3-add0-54e1-811b-6573aadf8c3e', 'D', 'Menolak dan menyarankannya mengambil nomor antrean.', 4), ('6adebf8a-9fc0-5fa1-b4fa-dc641ad77015', 'a2d132d3-add0-54e1-811b-6573aadf8c3e', 'E', 'Menjelaskan dengan sopan bahwa semua pasien dilayani sesuai antrean, kecuali kasus gawat darurat berdasarkan triase.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('a2d132d3-add0-54e1-811b-6573aadf8c3e', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: pelayanan tanpa pamrih (Pelayanan Publik).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('e4e84e88-f533-5608-a4ed-c8d4fa625261', 'TKP-0004', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Pelayanan Publik', 'Perbaikan kualitas layanan', 'sedang', 'Anda menemukan bahwa satu jenis layanan di unit Anda memerlukan lima tanda tangan sehingga prosesnya memakan waktu seminggu. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('41240c4b-fa86-5b82-9b3b-185f95ae7a7e', 'e4e84e88-f533-5608-a4ed-c8d4fa625261', 'A', 'Menyusun usulan penyederhanaan alur beserta data waktu layanan, lalu menyampaikannya kepada atasan.', 5), ('4293b054-8756-56b4-b939-7f06353eedd7', 'e4e84e88-f533-5608-a4ed-c8d4fa625261', 'B', 'Menjalankan prosedur seperti biasa karena sudah menjadi aturan.', 2), ('88ecdfbb-bbf2-5317-ad20-70a3b4118db1', 'e4e84e88-f533-5608-a4ed-c8d4fa625261', 'C', 'Mengeluhkan prosedur tersebut kepada rekan kerja.', 1), ('498fe0ee-357d-5c92-b0b4-9f7d6d4684ba', 'e4e84e88-f533-5608-a4ed-c8d4fa625261', 'D', 'Memberi tahu warga bahwa prosedurnya memang lama agar mereka maklum.', 3), ('9d9540b4-69c3-5879-9c53-3af2ae33463b', 'e4e84e88-f533-5608-a4ed-c8d4fa625261', 'E', 'Membantu warga melengkapi berkas sejak awal agar proses tidak tertahan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('e4e84e88-f533-5608-a4ed-c8d4fa625261', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 2, C = 1, D = 3, E = 4. Indikator yang diukur: perbaikan kualitas layanan (Pelayanan Publik).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('70c9af0b-68e7-52f9-8f22-8c2344d69101', 'TKP-0005', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Pelayanan Publik', 'Pelayanan inklusif', 'sedang', 'Seorang penyandang disabilitas netra datang untuk mengurus layanan. Formulir di kantor Anda hanya tersedia dalam bentuk cetak biasa. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('4d6cbc30-4522-5fd1-ac4b-2b4476744828', '70c9af0b-68e7-52f9-8f22-8c2344d69101', 'A', 'Memberikan formulir dan menunjukkan meja pengisian.', 1), ('f89f0b21-b7fe-5179-9cc0-22bf9c977d37', '70c9af0b-68e7-52f9-8f22-8c2344d69101', 'B', 'Memintanya datang kembali bersama pendamping.', 2), ('d5e23350-f5f5-589d-9bfd-4672cfff8f79', '70c9af0b-68e7-52f9-8f22-8c2344d69101', 'C', 'Meminta rekan lain untuk membantunya.', 3), ('8d9832b9-7dac-59c5-80d4-2c6c042696b2', '70c9af0b-68e7-52f9-8f22-8c2344d69101', 'D', 'Membacakan dan membantu mengisi formulir sesuai keterangannya, lalu mengusulkan formulir yang aksesibel kepada pimpinan.', 5), ('985b1f59-2941-5b31-8ce7-b6a3c7db3aba', '70c9af0b-68e7-52f9-8f22-8c2344d69101', 'E', 'Membantu mengisi formulir sesuai keterangannya.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('70c9af0b-68e7-52f9-8f22-8c2344d69101', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 5, E = 4. Indikator yang diukur: pelayanan inklusif (Pelayanan Publik).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 'TKP-0006', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Pelayanan Publik', 'Pelayanan tanpa pamrih', 'sedang', 'Setelah urusannya selesai, seorang warga menyodorkan amplop berisi uang sebagai tanda terima kasih. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('e4a0af00-fbaa-517f-845b-00fbb103550e', 'b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 'A', 'Menerimanya karena urusan sudah selesai dan diberikan dengan ikhlas.', 1), ('2b8e33b3-61a6-5cc9-aa5a-f8b13153cd39', 'b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 'B', 'Menolak dengan sopan sambil menjelaskan bahwa layanan tidak dipungut biaya dan ASN dilarang menerima gratifikasi.', 5), ('40c53370-b2c8-5948-b329-148ecefec7c0', 'b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 'C', 'Menolak dengan tegas tanpa memberi penjelasan.', 3), ('9a2051f6-9f30-5ccf-a38b-7c4754fb33f4', 'b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 'D', 'Menerimanya lalu memasukkannya ke kas kantor.', 2), ('95cf9c80-5825-58e0-8795-ce189abbc442', 'b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 'E', 'Menolak dan menyarankan warga mengisi survei kepuasan sebagai bentuk apresiasi.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 3, D = 2, E = 4. Indikator yang diukur: pelayanan tanpa pamrih (Pelayanan Publik).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('228737fc-1b10-5d4b-9beb-9691a83aae1b', 'TKP-0007', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Pelayanan Publik', 'Efektivitas pelayanan', 'sedang', 'Unit Anda menargetkan 50 pemohon terlayani setiap hari. Banyak pemohon bertanya panjang lebar sehingga target sering tidak tercapai. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('ea619920-ef69-579e-9f61-efbb42406c82', '228737fc-1b10-5d4b-9beb-9691a83aae1b', 'A', 'Mengabaikan pertanyaan di luar urusan pemohon.', 1), ('ce3d9553-f201-5442-9784-a4778509d2f5', '228737fc-1b10-5d4b-9beb-9691a83aae1b', 'B', 'Meminta pemohon membaca papan informasi sendiri.', 2), ('ee61ac5d-71c1-505b-89c7-920db8aed870', '228737fc-1b10-5d4b-9beb-9691a83aae1b', 'C', 'Membatasi waktu tanya jawab agar target tercapai.', 3), ('debd531e-44ef-5972-9841-da5659101960', '228737fc-1b10-5d4b-9beb-9691a83aae1b', 'D', 'Menjawab semua pertanyaan walaupun target tidak tercapai.', 4), ('060072f5-ac8c-59b5-99eb-9e75a58e371b', '228737fc-1b10-5d4b-9beb-9691a83aae1b', 'E', 'Menjawab pertanyaan secukupnya dan menyiapkan lembar informasi atau FAQ agar layanan efektif tanpa mengurangi kualitas.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('228737fc-1b10-5d4b-9beb-9691a83aae1b', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: efektivitas pelayanan (Pelayanan Publik).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('0a204588-a6af-59e9-aa4d-271df1b8db90', 'TKP-0008', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Pelayanan Publik', 'Perbaikan kualitas layanan', 'sedang', 'Seorang pemohon sudah dua kali datang karena salah memahami pengumuman persyaratan yang ternyata memang kurang jelas. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('61dfa282-cf87-5762-bfa3-c0da0846b285', '0a204588-a6af-59e9-aa4d-271df1b8db90', 'A', 'Menjelaskan bahwa informasi sudah tersedia di papan pengumuman.', 1), ('80342c21-4ffa-5c4b-853b-9c7cb924623d', '0a204588-a6af-59e9-aa4d-271df1b8db90', 'B', 'Meminta maaf dan memintanya kembali besok.', 2), ('9402a60d-979c-56a1-a835-12dab33f652f', '0a204588-a6af-59e9-aa4d-271df1b8db90', 'C', 'Meminta maaf, membantu menyelesaikan urusannya hari itu, dan mengusulkan perbaikan isi pengumuman.', 5), ('badb1fc8-c81f-5517-8f40-40c0c99a48ac', '0a204588-a6af-59e9-aa4d-271df1b8db90', 'D', 'Menjelaskan ulang persyaratan secara rinci.', 3), ('b8c03d89-136d-5ffc-8183-daceaec3a326', '0a204588-a6af-59e9-aa4d-271df1b8db90', 'E', 'Membantu menyelesaikan urusannya hari itu.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('0a204588-a6af-59e9-aa4d-271df1b8db90', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: perbaikan kualitas layanan (Pelayanan Publik).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 'TKP-0009', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Sosial Budaya', 'Adaptasi sosial', 'sedang', 'Anda ditempatkan di daerah yang bahasa dan adat istiadatnya sangat berbeda dengan daerah asal Anda. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('da1fdf36-6595-5d71-a61e-749601cbd646', '6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 'A', 'Mempelajari bahasa dan adat setempat serta aktif dalam kegiatan masyarakat.', 5), ('37ed250f-a889-5ab3-b1b4-17459464aa98', '6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 'B', 'Bergaul hanya dengan pegawai yang berasal dari daerah yang sama.', 1), ('5248dc01-0936-509b-a524-47f96af76d92', '6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 'C', 'Segera mengajukan permohonan mutasi.', 2), ('a1826112-0c97-5001-afd0-2784ab2221c4', '6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 'D', 'Menyesuaikan diri seperlunya selama di kantor.', 3), ('0fcd01d1-a285-5d9a-9e7c-c18edb557da5', '6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 'E', 'Mempelajari bahasa setempat agar mudah berkomunikasi dalam pekerjaan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 1, C = 2, D = 3, E = 4. Indikator yang diukur: adaptasi sosial (Sosial Budaya).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('11a25aee-f2fe-5426-8e0b-855863b978f5', 'TKP-0010', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Sosial Budaya', 'Toleransi', 'sedang', 'Rekan kerja yang berbeda agama mengundang Anda ke rumahnya saat merayakan hari raya. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('82635275-832c-57fb-8581-db7cb78aa551', '11a25aee-f2fe-5426-8e0b-855863b978f5', 'A', 'Tidak datang dan tidak memberi kabar.', 1), ('af9d5abd-ebb1-57d0-9288-16bc68fedff6', '11a25aee-f2fe-5426-8e0b-855863b978f5', 'B', 'Menolak karena berbeda keyakinan.', 2), ('abc7e73d-0700-53a0-8910-d383136135b1', '11a25aee-f2fe-5426-8e0b-855863b978f5', 'C', 'Mengirim ucapan selamat melalui pesan singkat.', 3), ('2934ac8c-4761-54db-9d8f-33ee1588329b', '11a25aee-f2fe-5426-8e0b-855863b978f5', 'D', 'Datang bersilaturahmi dengan tetap menjaga prinsip keyakinan saya.', 5), ('3c38e0f9-12cc-58d4-94b1-fb657c70a9a9', '11a25aee-f2fe-5426-8e0b-855863b978f5', 'E', 'Datang sebentar bersama rekan kerja lainnya.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('11a25aee-f2fe-5426-8e0b-855863b978f5', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 5, E = 4. Indikator yang diukur: toleransi (Sosial Budaya).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('7e3c0209-cdc9-594f-b420-a41717001e97', 'TKP-0011', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Sosial Budaya', 'Menghargai keberagaman', 'sedang', 'Dalam rapat, beberapa peserta menjadikan asal suku seorang rekan sebagai bahan candaan. Rekan tersebut tampak tidak nyaman. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('bbe309c5-4572-5587-8f0f-40d7016f1c63', '7e3c0209-cdc9-594f-b420-a41717001e97', 'A', 'Ikut tertawa agar suasana rapat tetap cair.', 1), ('7236fe84-5924-51df-9831-de2e8de6564f', '7e3c0209-cdc9-594f-b420-a41717001e97', 'B', 'Diam saja karena bukan urusan saya.', 2), ('e9feec10-b467-5bae-b2f7-7f386514cfc7', '7e3c0209-cdc9-594f-b420-a41717001e97', 'C', 'Mengingatkan dengan santun bahwa candaan tersebut dapat menyinggung, lalu mengajak kembali ke agenda rapat.', 5), ('391683d8-0848-5442-847f-67c0273fb4c9', '7e3c0209-cdc9-594f-b420-a41717001e97', 'D', 'Menghibur rekan tersebut setelah rapat selesai.', 3), ('d52daebd-25f1-5a03-b1d4-b483c848bf61', '7e3c0209-cdc9-594f-b420-a41717001e97', 'E', 'Mengalihkan pembicaraan ke agenda rapat.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('7e3c0209-cdc9-594f-b420-a41717001e97', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: menghargai keberagaman (Sosial Budaya).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('65276251-2729-5f7c-801d-48a883335e37', 'TKP-0012', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Sosial Budaya', 'Hubungan sosial positif', 'sedang', 'Masyarakat di tempat tugas Anda rutin bergotong royong setiap Minggu pagi, padahal hari Minggu adalah waktu istirahat Anda. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('f7adacdb-8384-50e9-8795-76d6d1d7f39a', '65276251-2729-5f7c-801d-48a883335e37', 'A', 'Tidak pernah ikut karena hari Minggu adalah hari libur.', 1), ('ee5e561b-351e-58ba-ac4d-d3cda5e7368b', '65276251-2729-5f7c-801d-48a883335e37', 'B', 'Ikut jika diminta langsung oleh ketua RT.', 2), ('b710672a-1dcc-553a-acf1-57ebefc771cd', '65276251-2729-5f7c-801d-48a883335e37', 'C', 'Ikut sesekali jika sedang tidak lelah.', 3), ('b5c88f4b-5c94-58ce-8abc-44bd406ea814', '65276251-2729-5f7c-801d-48a883335e37', 'D', 'Ikut serta jika tidak ada keperluan keluarga yang mendesak.', 4), ('ac4315d7-750a-5443-ab7b-7873c2607924', '65276251-2729-5f7c-801d-48a883335e37', 'E', 'Ikut serta secara rutin dan mengatur waktu istirahat di hari lain.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('65276251-2729-5f7c-801d-48a883335e37', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: hubungan sosial positif (Sosial Budaya).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 'TKP-0013', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Sosial Budaya', 'Adaptasi sosial', 'sedang', 'Atasan baru Anda berasal dari daerah dengan gaya bicara yang sangat lugas. Beberapa rekan merasa tersinggung dengan caranya memberi arahan. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('2fb4224b-ff3b-5f30-a7a2-623127bee3da', '8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 'A', 'Ikut membicarakan atasan di belakangnya.', 1), ('f716ed68-251e-5195-a440-e3f280d0f720', '8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 'B', 'Memahami perbedaan gaya komunikasi, fokus pada isi arahan, dan membantu menjembatani pemahaman rekan-rekan.', 5), ('db968120-f85f-55b6-bbf0-51a5b8969ce2', '8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 'C', 'Menyampaikan keberatan rekan-rekan kepada atasan dalam rapat terbuka.', 3), ('1784e3e6-121c-5eb5-9f7c-19c55673fb20', '8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 'D', 'Menghindari interaksi langsung dengan atasan.', 2), ('b319ae10-c43c-58bf-80be-c0c9dce49742', '8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 'E', 'Fokus menjalankan arahan tanpa terpengaruh gaya bicaranya.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 3, D = 2, E = 4. Indikator yang diukur: adaptasi sosial (Sosial Budaya).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('b0770127-a5ab-5a82-9e51-cab202dafaa6', 'TKP-0014', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Sosial Budaya', 'Komunitas harmonis', 'sedang', 'Rekan baru dari luar daerah sering salah paham dengan istilah lokal yang digunakan di kantor. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('d6a27c98-11be-53be-8954-2e0985a27364', 'b0770127-a5ab-5a82-9e51-cab202dafaa6', 'A', 'Menjelaskan arti istilah tersebut dan mengajaknya mengenal budaya setempat.', 5), ('d8f4126a-f63c-5942-a5f7-395b1871988b', 'b0770127-a5ab-5a82-9e51-cab202dafaa6', 'B', 'Menertawakannya karena terdengar lucu.', 1), ('5cc5fa8f-5ad9-5cde-8ef6-aabe466946ae', 'b0770127-a5ab-5a82-9e51-cab202dafaa6', 'C', 'Membiarkannya belajar sendiri.', 2), ('5e008d62-beab-5eda-ab81-d509da1e2d81', 'b0770127-a5ab-5a82-9e51-cab202dafaa6', 'D', 'Menggunakan bahasa Indonesia ketika berbicara dengannya.', 3), ('3506a1de-78a1-5fa7-8155-e5da5c43bda1', 'b0770127-a5ab-5a82-9e51-cab202dafaa6', 'E', 'Menjelaskan arti istilah setiap kali ia bertanya.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('b0770127-a5ab-5a82-9e51-cab202dafaa6', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 1, C = 2, D = 3, E = 4. Indikator yang diukur: komunitas harmonis (Sosial Budaya).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('c459212b-c302-5638-8896-c6c8cd66e32a', 'TKP-0015', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Sosial Budaya', 'Menghargai keberagaman', 'sedang', 'Program instansi Anda dinilai bertentangan dengan kebiasaan masyarakat adat setempat sehingga warga menolaknya. Sikap Anda sebagai pelaksana program ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('8c79326f-ce2e-5de1-a014-593c79ebabeb', 'c459212b-c302-5638-8896-c6c8cd66e32a', 'A', 'Tetap menjalankan program apa pun reaksi warga.', 2), ('119c3917-5b9e-5932-b18a-cd68388a8da1', 'c459212b-c302-5638-8896-c6c8cd66e32a', 'B', 'Menunda pelaksanaan tanpa berkoordinasi dengan atasan.', 1), ('d1f8ceff-b05e-559c-9f1c-f3c805335c1e', 'c459212b-c302-5638-8896-c6c8cd66e32a', 'C', 'Menyosialisasikan program secara berulang kepada warga.', 3), ('df5cdcb9-ca18-5932-a949-f1f2902b1cc0', 'c459212b-c302-5638-8896-c6c8cd66e32a', 'D', 'Berdialog dengan tokoh adat untuk mencari titik temu, lalu melaporkan masukan masyarakat kepada pimpinan.', 5), ('072d48e2-40b5-5d41-be59-052a97d15386', 'c459212b-c302-5638-8896-c6c8cd66e32a', 'E', 'Melibatkan tokoh adat dalam kegiatan sosialisasi program.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('c459212b-c302-5638-8896-c6c8cd66e32a', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 2, B = 1, C = 3, D = 5, E = 4. Indikator yang diukur: menghargai keberagaman (Sosial Budaya).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 'TKP-0016', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Jejaring Kerja', 'Kolaborasi eksternal', 'sedang', 'Anda menjadi koordinator kegiatan lintas unit. Salah satu unit selalu terlambat menyerahkan data sehingga laporan tertunda. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('71c3f62e-e454-5f3b-b30d-7d9d7703155d', '53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 'A', 'Menunggu sampai data diberikan.', 1), ('c3396683-86c5-5a1f-9c21-823f941b6096', '53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 'B', 'Menyusun laporan dengan data seadanya.', 2), ('a5d4d206-c4d0-56da-a091-131e0c979e15', '53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 'C', 'Melaporkan unit tersebut kepada pimpinan.', 3), ('b30ac069-d355-5bc7-8825-b9ce333cfac7', '53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 'D', 'Mengirim surat resmi berisi pengingat tenggat.', 4), ('b9fbb50a-fa3a-5c68-9993-8ecb5eabfb72', '53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 'E', 'Menghubungi penanggung jawab unit, menjelaskan kebutuhan dan tenggat, serta menawarkan bantuan teknis.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: kolaborasi eksternal (Jejaring Kerja).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 'TKP-0017', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Jejaring Kerja', 'Kerja sama tim', 'sedang', 'Seorang rekan satu tim tidak berkontribusi dalam penyusunan laporan bersama. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('cef17e62-9f0a-5fc6-b04a-469d68af295d', 'fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 'A', 'Membiarkannya.', 1), ('61e6288d-c469-51b5-a699-826130471634', 'fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 'B', 'Mengajaknya berdiskusi untuk mengetahui kendalanya dan membagi ulang tugas sesuai kemampuannya.', 5), ('0f0f209a-2a42-54f2-bdb1-18a556c45177', 'fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 'C', 'Mengerjakan bagiannya agar laporan selesai.', 2), ('a142b97b-cd13-56b1-a124-6bf394da2ff0', 'fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 'D', 'Melaporkannya kepada atasan.', 3), ('119d12a1-f140-5587-ba5f-2427d1be2b97', 'fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 'E', 'Mengingatkannya tentang tenggat laporan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 2, D = 3, E = 4. Indikator yang diukur: kerja sama tim (Jejaring Kerja).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('efdae42a-74b8-569b-b127-4012a193ea1b', 'TKP-0018', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Jejaring Kerja', 'Memelihara hubungan kerja', 'sedang', 'Anda ditugaskan bekerja sama dengan instansi lain yang pernah berselisih dengan instansi Anda. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('cd107bb7-fb4a-5138-84d3-3a850be54414', 'efdae42a-74b8-569b-b127-4012a193ea1b', 'A', 'Menolak karena pengalaman buruk sebelumnya.', 1), ('82cb75c3-5ac7-5f53-a843-0f267dc467ec', 'efdae42a-74b8-569b-b127-4012a193ea1b', 'B', 'Bekerja sama seadanya.', 2), ('37cd3aa3-0f38-5956-9a6b-388ab0aae29a', 'efdae42a-74b8-569b-b127-4012a193ea1b', 'C', 'Bekerja sama secara profesional dan fokus pada tujuan bersama.', 5), ('a388f306-9165-51e9-8a83-88b32a919c34', 'efdae42a-74b8-569b-b127-4012a193ea1b', 'D', 'Meminta rekan lain yang menangani kerja sama tersebut.', 3), ('bcf6f8f3-c0f9-5b43-8b49-c41a99ce4aeb', 'efdae42a-74b8-569b-b127-4012a193ea1b', 'E', 'Bekerja sama dengan membuat kesepakatan tertulis tentang pembagian peran.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('efdae42a-74b8-569b-b127-4012a193ea1b', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: memelihara hubungan kerja (Jejaring Kerja).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('5e13d357-5388-5de8-b640-fcfaab062fa2', 'TKP-0019', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Jejaring Kerja', 'Kerja sama tim', 'sedang', 'Usulan Anda ditolak dalam rapat tim, dan tim memilih usulan rekan lain. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('9dc91a9d-240e-51d3-8d7e-ab2ab6466df6', '5e13d357-5388-5de8-b640-fcfaab062fa2', 'A', 'Mendukung keputusan tim dan berkontribusi maksimal menjalankan usulan tersebut.', 5), ('5c185aa9-be79-5309-ab60-68b9bd52e9a0', '5e13d357-5388-5de8-b640-fcfaab062fa2', 'B', 'Tetap memaksakan usulan saya.', 1), ('84c3b66e-a8ea-5f2b-9b8b-a99b1d5d8819', '5e13d357-5388-5de8-b640-fcfaab062fa2', 'C', 'Menerima keputusan, tetapi tidak antusias.', 2), ('eed86842-03b2-510f-91f6-34e5154ef316', '5e13d357-5388-5de8-b640-fcfaab062fa2', 'D', 'Menerima keputusan tim.', 3), ('a8406657-176a-5dbc-a3f6-5b75426aa451', '5e13d357-5388-5de8-b640-fcfaab062fa2', 'E', 'Menerima keputusan dan menjalankan bagian tugas saya.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('5e13d357-5388-5de8-b640-fcfaab062fa2', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 1, C = 2, D = 3, E = 4. Indikator yang diukur: kerja sama tim (Jejaring Kerja).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('8219f11b-a707-5f9f-9f92-205f90ee6fd6', 'TKP-0020', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Jejaring Kerja', 'Komunikasi efektif', 'sedang', 'Anda menerima informasi penting dari unit lain yang juga dibutuhkan oleh unit ketiga untuk menyelesaikan pekerjaan bersama. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('17ec6061-31c9-5bcb-9c2f-31fcbe69619b', '8219f11b-a707-5f9f-9f92-205f90ee6fd6', 'A', 'Menyimpannya karena bukan tanggung jawab saya.', 1), ('14a006d0-6759-5873-86fe-372369064a28', '8219f11b-a707-5f9f-9f92-205f90ee6fd6', 'B', 'Membagikannya kepada rekan dekat di unit ketiga secara informal.', 2), ('849643f0-467d-58b6-ae88-e113b89bc5e2', '8219f11b-a707-5f9f-9f92-205f90ee6fd6', 'C', 'Memberi tahu unit ketiga jika mereka bertanya.', 3), ('735f06bd-0237-530e-b008-bc7e9ed45464', '8219f11b-a707-5f9f-9f92-205f90ee6fd6', 'D', 'Membagikan informasi tersebut kepada unit ketiga melalui jalur resmi agar pekerjaan bersama lancar.', 5), ('ec5ed365-ab77-5981-b41b-8b49849cc738', '8219f11b-a707-5f9f-9f92-205f90ee6fd6', 'E', 'Memberi tahu atasan agar informasi diteruskan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('8219f11b-a707-5f9f-9f92-205f90ee6fd6', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 5, E = 4. Indikator yang diukur: komunikasi efektif (Jejaring Kerja).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('6f5ad826-5046-5d4b-97ea-63c8a495832c', 'TKP-0021', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Jejaring Kerja', 'Kolaborasi internal', 'sedang', 'Seorang rekan senior menolak menggunakan sistem kerja baru yang sudah disepakati tim. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('70db7cd2-5374-59fe-ae5a-7048eb0364a8', '6f5ad826-5046-5d4b-97ea-63c8a495832c', 'A', 'Membiarkannya karena ia lebih senior.', 1), ('fe3b532e-bec1-53cb-abd9-c55eb2f8e5e5', '6f5ad826-5046-5d4b-97ea-63c8a495832c', 'B', 'Mengerjakan bagiannya di sistem baru.', 2), ('43748f13-eb8b-5af4-af6c-c71d594656d9', '6f5ad826-5046-5d4b-97ea-63c8a495832c', 'C', 'Melaporkannya kepada atasan.', 3), ('adc002a9-9f7c-5ae0-b967-dbb34be8f822', '6f5ad826-5046-5d4b-97ea-63c8a495832c', 'D', 'Mengingatkannya bahwa sistem baru merupakan kesepakatan tim.', 4), ('dfe43fad-d135-544b-9c03-61f7c49b033a', '6f5ad826-5046-5d4b-97ea-63c8a495832c', 'E', 'Menawarkan diri mendampinginya dan menjelaskan manfaat sistem baru dengan santun.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('6f5ad826-5046-5d4b-97ea-63c8a495832c', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: kolaborasi internal (Jejaring Kerja).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('c287dd80-2efa-5854-8348-938a40f0c563', 'TKP-0022', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Jejaring Kerja', 'Memelihara hubungan kerja', 'sedang', 'Dua rekan kerja berkonflik sehingga kinerja tim terganggu. Anda bukan atasan mereka. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('8225efca-0031-5a6d-b0a7-44c4882c755e', 'c287dd80-2efa-5854-8348-938a40f0c563', 'A', 'Memihak rekan yang menurut saya benar.', 1), ('1de737a7-24b6-54ce-8b87-8ffda79d1c6e', 'c287dd80-2efa-5854-8348-938a40f0c563', 'B', 'Menjadi penengah dengan mengajak keduanya berbicara dan fokus pada kepentingan tim.', 5), ('c65925a7-a4a2-52c3-9def-b1420f93166b', 'c287dd80-2efa-5854-8348-938a40f0c563', 'C', 'Menghindari keduanya agar tidak terlibat.', 2), ('b1278323-e824-5362-98a9-63a0983265c7', 'c287dd80-2efa-5854-8348-938a40f0c563', 'D', 'Melaporkan konflik tersebut kepada atasan.', 3), ('c6238a70-a3bd-5b71-b19f-e55cf751bede', 'c287dd80-2efa-5854-8348-938a40f0c563', 'E', 'Mengajak keduanya tetap fokus pada pekerjaan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('c287dd80-2efa-5854-8348-938a40f0c563', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 2, D = 3, E = 4. Indikator yang diukur: memelihara hubungan kerja (Jejaring Kerja).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('3cf57084-259b-51b9-a2f3-c5b3f126d00d', 'TKP-0023', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Jejaring Kerja', 'Mendorong peran aktif berbagai pihak', 'sedang', 'Instansi Anda meluncurkan program literasi digital, tetapi partisipasi warga sangat rendah. Sikap Anda sebagai pelaksana ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('5b6ebb38-2490-5d64-a1f0-e00ada5959f7', '3cf57084-259b-51b9-a2f3-c5b3f126d00d', 'A', 'Menunggu warga datang dengan sendirinya.', 1), ('fe3f81a1-1d1d-5561-8c14-7b22822d388c', '3cf57084-259b-51b9-a2f3-c5b3f126d00d', 'B', 'Melaporkan rendahnya partisipasi kepada atasan.', 2), ('ba7911ae-523a-52a9-a27c-e2fcb4aa4a33', '3cf57084-259b-51b9-a2f3-c5b3f126d00d', 'C', 'Menggandeng karang taruna, PKK, dan tokoh masyarakat sebagai mitra penggerak program.', 5), ('c8e4fd14-984e-5825-9ce4-36f0c00417fd', '3cf57084-259b-51b9-a2f3-c5b3f126d00d', 'D', 'Menambah sosialisasi melalui spanduk.', 3), ('f84ff105-0742-5d34-b6f3-b06b1f83ceb1', '3cf57084-259b-51b9-a2f3-c5b3f126d00d', 'E', 'Mengadakan kegiatan di balai desa dengan hadiah bagi peserta.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('3cf57084-259b-51b9-a2f3-c5b3f126d00d', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: mendorong peran aktif berbagai pihak (Jejaring Kerja).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('a1b7cb9b-d4be-583a-93ce-85378205042c', 'TKP-0024', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Adaptasi Teknologi Informasi dan Komunikasi', 'Penerimaan perubahan teknologi', 'sedang', 'Kantor Anda mulai menerapkan aplikasi persuratan elektronik, sedangkan Anda belum menguasainya. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('6929f82a-1ff4-57b1-aa04-22f3582d0af3', 'a1b7cb9b-d4be-583a-93ce-85378205042c', 'A', 'Mempelajari panduan, mengikuti pelatihan, bertanya kepada admin, lalu segera menerapkannya.', 5), ('da42e5bf-1803-5b5f-9705-b3dd19bab86e', 'a1b7cb9b-d4be-583a-93ce-85378205042c', 'B', 'Tetap menggunakan cara manual.', 1), ('b424a05c-d4a3-5f72-a438-528ec2d90244', 'a1b7cb9b-d4be-583a-93ce-85378205042c', 'C', 'Meminta rekan mengerjakan persuratan saya.', 2), ('47ffcf60-b236-51ea-9f88-b5dff52ce71d', 'a1b7cb9b-d4be-583a-93ce-85378205042c', 'D', 'Mempelajarinya jika ada waktu luang.', 3), ('60d4e3b6-cea8-5f05-9125-0f75b6acd2a9', 'a1b7cb9b-d4be-583a-93ce-85378205042c', 'E', 'Mengikuti pelatihan yang diadakan kantor.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('a1b7cb9b-d4be-583a-93ce-85378205042c', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 1, C = 2, D = 3, E = 4. Indikator yang diukur: penerimaan perubahan teknologi (Adaptasi Teknologi Informasi dan Komunikasi).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 'TKP-0025', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Adaptasi Teknologi Informasi dan Komunikasi', 'Etika dan keamanan TIK', 'sedang', 'Anda menerima email yang tampak resmi berisi tautan dan permintaan login ulang akun kantor. Alamat pengirimnya mencurigakan. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('aafb090d-c275-53f8-bd85-e0dda49e4d3c', 'c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 'A', 'Mengklik tautan untuk memastikan.', 1), ('cef710c1-03da-52d4-907d-3ce9e489dc2f', 'c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 'B', 'Meneruskan email kepada rekan untuk ditanyakan.', 2), ('5f5123ed-da5a-538b-b626-118b56628c3c', 'c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 'C', 'Menghapus email tersebut.', 3), ('14da165a-f900-5d1e-91f5-6c14cdea8eff', 'c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 'D', 'Tidak mengklik tautan, melaporkannya ke tim TI, dan mengingatkan rekan agar waspada.', 5), ('0270d6f3-ffdf-5b88-9b61-537d2ab1eed2', 'c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 'E', 'Tidak mengklik tautan dan melaporkannya ke tim TI.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 5, E = 4. Indikator yang diukur: etika dan keamanan tik (Adaptasi Teknologi Informasi dan Komunikasi).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 'TKP-0026', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Adaptasi Teknologi Informasi dan Komunikasi', 'Peningkatan efektivitas tugas', 'sedang', 'Data pelayanan di unit Anda masih direkap manual di kertas dan beberapa kali hilang. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('cf53999e-f988-5551-85e7-5bd6ad904b4b', 'a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 'A', 'Membiarkannya karena sudah berjalan lama.', 1), ('73f4cdad-56e4-5df7-b3ce-693260436bd5', 'a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 'B', 'Membuat salinan fotokopi setiap rekap.', 2), ('a02d67b6-54c1-5659-96d9-bb23b5b0e395', 'a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 'C', 'Menyimpan berkas di lemari terkunci.', 3), ('36fb30e3-d159-5e2a-bf66-79323cee64eb', 'a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 'D', 'Memindai dokumen dan menyimpannya di folder komputer.', 4), ('d8d45a9b-fb2c-5d89-90eb-f8a365fc9512', 'a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 'E', 'Mengusulkan dan membuat sistem rekap digital sederhana dengan pencadangan data berkala.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: peningkatan efektivitas tugas (Adaptasi Teknologi Informasi dan Komunikasi).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 'TKP-0027', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Adaptasi Teknologi Informasi dan Komunikasi', 'Etika dan keamanan TIK', 'sedang', 'Seorang rekan meminta kata sandi akun sistem kepegawaian Anda karena akunnya terkunci. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('c0b6bcd8-128d-5cea-9e82-7e2319cca065', '7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 'A', 'Memberikan kata sandi karena ia rekan dekat.', 1), ('a2a2f1b9-f285-57dc-bdfb-cb66af14ae11', '7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 'B', 'Menolak memberikan kata sandi dan membantunya menghubungi admin untuk membuka akunnya.', 5), ('1ea82887-e05b-5a4f-a44e-89a9612d8adf', '7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 'C', 'Memberikan kata sandi, lalu menggantinya setelah ia selesai.', 2), ('ba3e4258-94bb-5ca8-8aa6-3d5a52aa6e86', '7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 'D', 'Menolak memberikan kata sandi.', 3), ('71926c31-2298-5ce4-bc99-f10394fa4b1f', '7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 'E', 'Menyarankannya menghubungi admin sistem.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 2, D = 3, E = 4. Indikator yang diukur: etika dan keamanan tik (Adaptasi Teknologi Informasi dan Komunikasi).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('acdc23bd-d8c7-504a-9722-57339cecf775', 'TKP-0028', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Adaptasi Teknologi Informasi dan Komunikasi', 'Peningkatan efektivitas tugas', 'sedang', 'Anda diminta menyusun laporan bulanan yang selama ini dikerjakan manual selama tiga hari. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('2bcae1bf-0be0-5bee-bf2a-6d5af1c9092a', 'acdc23bd-d8c7-504a-9722-57339cecf775', 'A', 'Meminta tambahan staf.', 1), ('c7b28923-4d92-5ab8-a0d0-8e320b6c788c', 'acdc23bd-d8c7-504a-9722-57339cecf775', 'B', 'Tetap mengerjakan secara manual karena sudah terbiasa.', 2), ('8de521f4-fc23-55c2-9442-f4f02a004593', 'acdc23bd-d8c7-504a-9722-57339cecf775', 'C', 'Memanfaatkan rumus dan templat otomatis sehingga laporan lebih cepat dan akurat, lalu membagikannya kepada rekan.', 5), ('e2409f46-117e-5156-baa1-8706c4fe4bdd', 'acdc23bd-d8c7-504a-9722-57339cecf775', 'D', 'Lembur agar laporan selesai tepat waktu.', 3), ('121ac4a8-f854-5e9e-be65-c0af14a823c2', 'acdc23bd-d8c7-504a-9722-57339cecf775', 'E', 'Mempelajari cara otomatisasi jika ada waktu luang.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('acdc23bd-d8c7-504a-9722-57339cecf775', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: peningkatan efektivitas tugas (Adaptasi Teknologi Informasi dan Komunikasi).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('3ee293ba-6a14-5934-9ed1-251faef2bf13', 'TKP-0029', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Adaptasi Teknologi Informasi dan Komunikasi', 'Pemanfaatan TIK secara bijak', 'sedang', 'Hoaks tentang kebijakan instansi Anda menyebar di grup WhatsApp warga tempat Anda tinggal. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('6343d7eb-3088-5444-8f15-c46d9bc60a2b', '3ee293ba-6a14-5934-9ed1-251faef2bf13', 'A', 'Mengklarifikasi dengan informasi resmi, membagikan tautan sumber resmi, dan berkoordinasi dengan bagian humas.', 5), ('17531dfb-d3fd-544f-bdf2-65c8f2a9a324', '3ee293ba-6a14-5934-9ed1-251faef2bf13', 'B', 'Membiarkannya.', 1), ('7f0beb8a-eac5-5b98-aef8-5ab2395aa6c6', '3ee293ba-6a14-5934-9ed1-251faef2bf13', 'C', 'Keluar dari grup tersebut.', 2), ('a26f1489-4830-5698-86c3-e3586cde187d', '3ee293ba-6a14-5934-9ed1-251faef2bf13', 'D', 'Meminta penyebar menghapus pesan tersebut.', 3), ('deedfa70-b0c1-5752-bff6-43e90f5c6e47', '3ee293ba-6a14-5934-9ed1-251faef2bf13', 'E', 'Membagikan siaran pers resmi instansi.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('3ee293ba-6a14-5934-9ed1-251faef2bf13', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 1, C = 2, D = 3, E = 4. Indikator yang diukur: pemanfaatan tik secara bijak (Adaptasi Teknologi Informasi dan Komunikasi).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 'TKP-0030', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Adaptasi Teknologi Informasi dan Komunikasi', 'Peningkatan efektivitas tugas', 'sedang', 'Rapat koordinasi rutin dengan kantor daerah lain memerlukan biaya perjalanan dinas yang besar. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('28d52482-fb53-5078-abef-24e03b378b99', 'b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 'A', 'Tidak menghadiri rapat.', 1), ('5a3538e1-6dc4-54c0-bbf7-0a901a0a2979', 'b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 'B', 'Tetap melakukan perjalanan dinas seperti biasa.', 2), ('f1973692-d750-579a-b940-f82be1d7d2d9', 'b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 'C', 'Mengirim perwakilan saja.', 3), ('08008333-24be-591d-916e-0446b89a99e1', 'b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 'D', 'Mengusulkan rapat daring melalui platform resmi instansi agar hemat biaya dan waktu.', 5), ('a8d095ef-461d-58f4-bf78-b422d8814bfa', 'b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 'E', 'Mengusulkan rapat hibrida bagi peserta yang lokasinya jauh.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 5, E = 4. Indikator yang diukur: peningkatan efektivitas tugas (Adaptasi Teknologi Informasi dan Komunikasi).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('19767b76-510c-52e9-a6d5-87fdfcc8838a', 'TKP-0031', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Antiradikalisme', 'Menerima perbedaan ideologi sesuai Pancasila', 'sedang', 'Seorang teman mengajak Anda bergabung dengan kelompok kajian yang menganggap Pancasila bertentangan dengan agama dan ingin mengganti ideologi negara. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('921548d1-7caf-584d-9c30-a7f2d36990b3', '19767b76-510c-52e9-a6d5-87fdfcc8838a', 'A', 'Bergabung karena ingin tahu isi kajiannya.', 1), ('58216e50-a460-5f39-af18-6ab94ffab66c', '19767b76-510c-52e9-a6d5-87fdfcc8838a', 'B', 'Menjauhi teman tersebut.', 2), ('f0ad40c6-3039-5b3e-9dbb-a471b8ddda06', '19767b76-510c-52e9-a6d5-87fdfcc8838a', 'C', 'Menolak tanpa memberi penjelasan.', 3), ('c6dcdf6f-0be4-58bb-964d-6cb901b6df78', '19767b76-510c-52e9-a6d5-87fdfcc8838a', 'D', 'Menolak dan menjelaskan bahwa Pancasila adalah kesepakatan bangsa.', 4), ('bf938016-eebf-5531-8ed2-b523fa4b6a5e', '19767b76-510c-52e9-a6d5-87fdfcc8838a', 'E', 'Menolak dengan tegas, mengingatkan teman tersebut, dan melapor kepada pihak berwenang bila ada indikasi kegiatan yang membahayakan.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('19767b76-510c-52e9-a6d5-87fdfcc8838a', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: menerima perbedaan ideologi sesuai pancasila (Antiradikalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('1edd4187-b0d8-5c75-b14b-f745db80f8fa', 'TKP-0032', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Antiradikalisme', 'Menolak kekerasan', 'sedang', 'Seorang rekan membagikan konten ujaran kebencian terhadap kelompok agama tertentu di grup WhatsApp kantor. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('c4678726-23ea-55d1-82e8-33bd0c22b8ae', '1edd4187-b0d8-5c75-b14b-f745db80f8fa', 'A', 'Ikut menanggapi konten tersebut.', 1), ('2a9f6b2c-a2fc-54d3-a110-7bffe7b4799d', '1edd4187-b0d8-5c75-b14b-f745db80f8fa', 'B', 'Menegurnya secara pribadi, menjelaskan bahayanya, dan memintanya menghapus konten; jika berulang, melapor kepada atasan.', 5), ('21ac7df6-3273-53d3-93f4-9509c98daf80', '1edd4187-b0d8-5c75-b14b-f745db80f8fa', 'C', 'Diam saja.', 2), ('3bfd8918-6729-588f-b4f1-2ecadec54316', '1edd4187-b0d8-5c75-b14b-f745db80f8fa', 'D', 'Keluar dari grup.', 3), ('303085be-a5d6-5cef-84bb-322564d8a775', '1edd4187-b0d8-5c75-b14b-f745db80f8fa', 'E', 'Melapor kepada admin grup agar konten dihapus.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('1edd4187-b0d8-5c75-b14b-f745db80f8fa', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 2, D = 3, E = 4. Indikator yang diukur: menolak kekerasan (Antiradikalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('92e9953d-0c58-57db-9989-084ec8c92941', 'TKP-0033', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Antiradikalisme', 'Menolak kekerasan', 'sedang', 'Dalam kegiatan pembinaan remaja, seorang peserta bertanya apakah kekerasan dibenarkan untuk membela agama. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('51b041ea-976b-587d-8416-633469305171', '92e9953d-0c58-57db-9989-084ec8c92941', 'A', 'Menjawab bahwa hal itu tergantung situasinya.', 1), ('3919ae42-6d16-5581-b95a-8c30083b169b', '92e9953d-0c58-57db-9989-084ec8c92941', 'B', 'Menghindari pertanyaan tersebut.', 2), ('ecc445d8-3d12-598c-bc3d-d0657aaeec4a', '92e9953d-0c58-57db-9989-084ec8c92941', 'C', 'Menjelaskan bahwa kekerasan tidak dibenarkan, setiap agama mengajarkan perdamaian, dan perbedaan diselesaikan melalui dialog serta jalur hukum.', 5), ('c8968180-7af6-5692-9313-2fd5dfa6be2b', '92e9953d-0c58-57db-9989-084ec8c92941', 'D', 'Menyarankannya bertanya kepada tokoh agama.', 3), ('507b2d16-9051-5c19-b938-f35b559e5474', '92e9953d-0c58-57db-9989-084ec8c92941', 'E', 'Menjelaskan bahwa kekerasan melanggar hukum.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('92e9953d-0c58-57db-9989-084ec8c92941', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: menolak kekerasan (Antiradikalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 'TKP-0034', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Antiradikalisme', 'Berpikir dan bertindak bijak', 'sedang', 'Tetangga baru Anda sangat tertutup, sering menerima tamu pada malam hari, dan terlihat menyimpan banyak bahan kimia mencurigakan. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('f391185a-2dc5-5fab-9f63-671dacbd8503', '88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 'A', 'Melaporkannya kepada ketua RT atau aparat setempat agar ditindaklanjuti sesuai prosedur tanpa main hakim sendiri.', 5), ('c787d145-57d1-590b-aced-5c2dc5c07513', '88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 'B', 'Mengajak warga menggerebek rumahnya.', 1), ('7a6883c8-97fc-57b2-984f-75763bfcb415', '88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 'C', 'Menyebarkan kecurigaan tersebut di grup warga.', 2), ('e6605cba-b60d-5542-abec-00ad7940af3c', '88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 'D', 'Mengamati terlebih dahulu.', 3), ('ef0236c1-725c-5057-a82c-1efa8223c8b4', '88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 'E', 'Menanyakan kepada ketua RT apakah tetangga tersebut sudah melapor sebagai warga baru.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 1, C = 2, D = 3, E = 4. Indikator yang diukur: berpikir dan bertindak bijak (Antiradikalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('8c5970b3-930e-5f33-bfc7-caed5ca1443b', 'TKP-0035', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Antiradikalisme', 'Menolak kekerasan', 'sedang', 'Anda menemukan akun media sosial yang merekrut anak muda untuk bergabung dengan kelompok bersenjata di luar negeri. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('45252720-9865-5e1c-9053-bed690361938', '8c5970b3-930e-5f33-bfc7-caed5ca1443b', 'A', 'Mengabaikannya.', 1), ('ee7a21bd-54bd-5359-b2c4-5c35188fcbd1', '8c5970b3-930e-5f33-bfc7-caed5ca1443b', 'B', 'Berdebat dengan pemilik akun di kolom komentar.', 2), ('4c988efc-6c64-5f11-8072-b1e3352b8265', '8c5970b3-930e-5f33-bfc7-caed5ca1443b', 'C', 'Membagikan tangkapan layar disertai kecaman.', 3), ('0255de12-8b85-52e0-a475-dd59202c05f6', '8c5970b3-930e-5f33-bfc7-caed5ca1443b', 'D', 'Melaporkan akun ke platform dan kanal aduan konten pemerintah, serta mengingatkan anak muda di lingkungan saya.', 5), ('3162778a-466e-599c-8cb6-7ede55c82c55', '8c5970b3-930e-5f33-bfc7-caed5ca1443b', 'E', 'Melaporkan akun tersebut ke platform.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('8c5970b3-930e-5f33-bfc7-caed5ca1443b', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 5, E = 4. Indikator yang diukur: menolak kekerasan (Antiradikalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 'TKP-0036', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Antiradikalisme', 'Menolak pemaksaan kehendak', 'sedang', 'Panitia pengajian di kantor mengundang penceramah yang dikenal sering menyampaikan ceramah intoleran. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('6491dc24-78fc-5747-97e7-16e243b6c7f7', '9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 'A', 'Memprotesnya di media sosial.', 1), ('843334dd-1ed8-5398-9ab8-f9b34db03b7f', '9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 'B', 'Ikut hadir seperti biasa.', 2), ('3d322ef8-5ddf-5272-973f-401d25f3558d', '9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 'C', 'Tidak menghadiri pengajian tersebut.', 3), ('97ce9150-1e17-5e4b-8044-050a1f63e019', '9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 'D', 'Menyampaikan keberatan kepada panitia.', 4), ('2e528032-4dae-5d4f-ace6-c199376e225d', '9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 'E', 'Menyampaikan keberatan kepada panitia disertai alasan dan mengusulkan penceramah yang moderat dan menyejukkan.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: menolak pemaksaan kehendak (Antiradikalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('e5fde197-8744-56fb-8b47-8fd6f8bd840a', 'TKP-0037', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Antiradikalisme', 'Menolak pemaksaan kehendak', 'sedang', 'Warga sekitar meminta Anda menandatangani petisi penolakan pendirian rumah ibadah agama lain yang telah memenuhi seluruh persyaratan izin. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('be143576-ac12-5595-91f3-e463f6dadde5', 'e5fde197-8744-56fb-8b47-8fd6f8bd840a', 'A', 'Menandatanganinya agar diterima oleh warga.', 1), ('34a734d6-4b54-56c5-bcd0-2972b24d899a', 'e5fde197-8744-56fb-8b47-8fd6f8bd840a', 'B', 'Menolak menandatangani dan mengajak warga menghormati hak beribadah sesuai aturan.', 5), ('c90c4889-1905-5327-8e9c-0c2e11ebf2c8', 'e5fde197-8744-56fb-8b47-8fd6f8bd840a', 'C', 'Menandatangani, tetapi tidak ikut aksi penolakan.', 2), ('ccc0401a-4e3a-5399-b293-b3f583e15109', 'e5fde197-8744-56fb-8b47-8fd6f8bd840a', 'D', 'Tidak menandatangani tanpa memberikan alasan.', 3), ('2dd0142e-1025-5d01-a969-c35b5c16de32', 'e5fde197-8744-56fb-8b47-8fd6f8bd840a', 'E', 'Menolak dan menjelaskan bahwa izin pendiriannya sudah sesuai aturan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('e5fde197-8744-56fb-8b47-8fd6f8bd840a', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 2, D = 3, E = 4. Indikator yang diukur: menolak pemaksaan kehendak (Antiradikalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('c8346928-9a87-5182-b8be-16aa1fd23cd1', 'TKP-0038', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Profesionalisme', 'Keahlian sesuai bidang', 'sedang', 'Anda diberi tugas di luar bidang keahlian Anda dengan tenggat yang ketat. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('5e92b9cd-678d-57fb-acc1-76ef20778e14', 'c8346928-9a87-5182-b8be-16aa1fd23cd1', 'A', 'Menolak karena bukan bidang saya.', 1), ('35247836-6289-56f0-a9bb-f3f6dd3f9039', 'c8346928-9a87-5182-b8be-16aa1fd23cd1', 'B', 'Menerima, tetapi mengerjakannya seadanya.', 2), ('496e4c96-9fe3-5abf-9167-02df9081cef2', 'c8346928-9a87-5182-b8be-16aa1fd23cd1', 'C', 'Menerima, mempelajarinya dengan cepat, berkonsultasi dengan rekan yang ahli, dan menyelesaikannya tepat waktu.', 5), ('7a8b1130-6fd3-5122-bf15-c451bcec337b', 'c8346928-9a87-5182-b8be-16aa1fd23cd1', 'D', 'Meminta perpanjangan waktu.', 3), ('02b01e2d-dd78-5ef7-9c51-dde12bbf42d0', 'c8346928-9a87-5182-b8be-16aa1fd23cd1', 'E', 'Menerima dan meminta bimbingan atasan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('c8346928-9a87-5182-b8be-16aa1fd23cd1', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: keahlian sesuai bidang (Profesionalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('b3580f43-fbea-5559-ba31-d39df6ebc98b', 'TKP-0039', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Profesionalisme', 'Akuntabilitas', 'sedang', 'Anda menyadari ada kesalahan data dalam laporan yang sudah dikirim kepada pimpinan. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('5e033b02-18e8-53ef-bd00-82d78cb0d6bf', 'b3580f43-fbea-5559-ba31-d39df6ebc98b', 'A', 'Segera melaporkan kesalahan, menyampaikan perbaikannya, dan mengevaluasi proses kerja agar tidak terulang.', 5), ('5591f7bb-daff-5837-814d-3249b4549952', 'b3580f43-fbea-5559-ba31-d39df6ebc98b', 'B', 'Diam dan berharap tidak ketahuan.', 1), ('d39c9c53-b3a5-5a0d-bc4f-ee6c8167c557', 'b3580f43-fbea-5559-ba31-d39df6ebc98b', 'C', 'Menyalahkan sistem yang digunakan.', 2), ('9c75241f-4078-55d5-bb5b-e2747faf7deb', 'b3580f43-fbea-5559-ba31-d39df6ebc98b', 'D', 'Memperbaikinya diam-diam pada laporan berikutnya.', 3), ('8d4d3203-05ac-58bf-beb5-35e258f82a5a', 'b3580f43-fbea-5559-ba31-d39df6ebc98b', 'E', 'Melaporkan kesalahan tersebut kepada atasan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('b3580f43-fbea-5559-ba31-d39df6ebc98b', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 1, C = 2, D = 3, E = 4. Indikator yang diukur: akuntabilitas (Profesionalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('ffe169ed-4372-557f-8165-8ebce291f0de', 'TKP-0040', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Profesionalisme', 'Komitmen kerja', 'sedang', 'Menjelang jam pulang, pekerjaan Anda masih menumpuk, sedangkan Anda memiliki acara keluarga. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('fa23aa0f-e997-57c6-8a06-e1657b41a740', 'ffe169ed-4372-557f-8165-8ebce291f0de', 'A', 'Pulang dan meninggalkan seluruh pekerjaan.', 1), ('e3c96e26-5bae-5be6-abf8-6afbd0303ce4', 'ffe169ed-4372-557f-8165-8ebce291f0de', 'B', 'Meminta rekan menyelesaikan pekerjaan saya.', 2), ('ca7e114a-9ba8-51dc-a8f8-7be4c87f6496', 'ffe169ed-4372-557f-8165-8ebce291f0de', 'C', 'Lembur sampai semua pekerjaan selesai dan membatalkan acara keluarga.', 3), ('c2e69fb7-4ad2-5cef-aed1-67fea6f98176', 'ffe169ed-4372-557f-8165-8ebce291f0de', 'D', 'Menyusun prioritas, menyelesaikan yang mendesak, dan mengatur sisa pekerjaan agar selesai sesuai tenggat.', 5), ('f381fe0c-fb45-53a9-a7e4-21209904ed44', 'ffe169ed-4372-557f-8165-8ebce291f0de', 'E', 'Menyelesaikan pekerjaan yang mendesak, lalu pulang.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('ffe169ed-4372-557f-8165-8ebce291f0de', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 5, E = 4. Indikator yang diukur: komitmen kerja (Profesionalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('0eff8087-5a11-576f-8f41-48de6ce9546b', 'TKP-0041', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Profesionalisme', 'Integritas', 'sedang', 'Atasan meminta Anda mempercepat pencairan anggaran kegiatan, padahal dokumen pertanggungjawabannya belum lengkap. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('14e9612c-115d-5ca3-95da-4a4a0afac90e', '0eff8087-5a11-576f-8f41-48de6ce9546b', 'A', 'Langsung melaksanakan perintah atasan.', 1), ('b227bd99-6490-56a3-9da8-8d9c4b681386', '0eff8087-5a11-576f-8f41-48de6ce9546b', 'B', 'Melaksanakannya sambil meminta perintah tertulis.', 2), ('92a7d9a9-597f-5b79-8b75-7d50231b9fd6', '0eff8087-5a11-576f-8f41-48de6ce9546b', 'C', 'Menolak tanpa memberikan penjelasan.', 3), ('d73bdac7-8ed9-51a2-87f6-b56ec3e70f6d', '0eff8087-5a11-576f-8f41-48de6ce9546b', 'D', 'Menunda pencairan sampai dokumen lengkap.', 4), ('4f530ff7-1be6-577c-a4af-c26db24dc068', '0eff8087-5a11-576f-8f41-48de6ce9546b', 'E', 'Menjelaskan aturan yang berlaku dengan santun dan menawarkan solusi percepatan sesuai prosedur.', 5) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('0eff8087-5a11-576f-8f41-48de6ce9546b', 'Respons paling ideal adalah opsi E (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 4, E = 5. Indikator yang diukur: integritas (Profesionalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('8a1e3918-070c-5c4a-9eff-089cb6930a7b', 'TKP-0042', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Profesionalisme', 'Pengembangan kompetensi', 'sedang', 'Anda ditawari pelatihan peningkatan kompetensi pada akhir pekan tanpa uang saku. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('7a9fd77f-63bc-5008-a17d-4939a46288eb', '8a1e3918-070c-5c4a-9eff-089cb6930a7b', 'A', 'Menolak karena tidak ada uang saku.', 1), ('56b36413-f330-5b80-8547-9ffc6681b2c9', '8a1e3918-070c-5c4a-9eff-089cb6930a7b', 'B', 'Mengikutinya karena pelatihan tersebut meningkatkan kompetensi dan kinerja saya.', 5), ('8e457640-b840-54b2-898f-a393405ea023', '8a1e3918-070c-5c4a-9eff-089cb6930a7b', 'C', 'Mengikutinya jika diwajibkan.', 2), ('7efffd4a-a5b0-54ff-84ea-bd331a407f7b', '8a1e3918-070c-5c4a-9eff-089cb6930a7b', 'D', 'Mengikuti sebagian sesi saja.', 3), ('8e50fd01-d3e5-50e6-82d2-95695cf13cdf', '8a1e3918-070c-5c4a-9eff-089cb6930a7b', 'E', 'Mengikutinya jika tidak ada agenda keluarga.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('8a1e3918-070c-5c4a-9eff-089cb6930a7b', 'Respons paling ideal adalah opsi B (skor 5). Urutan skor: A = 1, B = 5, C = 2, D = 3, E = 4. Indikator yang diukur: pengembangan kompetensi (Profesionalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('b389d34a-c94e-522f-b6e4-adf946459d1a', 'TKP-0043', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Profesionalisme', 'Integritas', 'sedang', 'Seorang rekan mengklaim hasil kerja Anda sebagai hasil kerjanya di depan atasan. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('74c9d70b-4b6d-5b74-96d8-99f78c09b398', 'b389d34a-c94e-522f-b6e4-adf946459d1a', 'A', 'Mempermalukannya di depan atasan.', 1), ('51a517c2-9bd5-5cbb-8378-b62c4a370f91', 'b389d34a-c94e-522f-b6e4-adf946459d1a', 'B', 'Diam, tetapi tidak mau bekerja sama dengannya lagi.', 2), ('78ebf116-ec2d-5895-a8fc-ab0cb47400b0', 'b389d34a-c94e-522f-b6e4-adf946459d1a', 'C', 'Membicarakannya secara pribadi dengan rekan tersebut, lalu bila perlu menyampaikan fakta kepada atasan disertai bukti.', 5), ('6c00f9f4-926a-5225-a5fd-fbe495a4ac2e', 'b389d34a-c94e-522f-b6e4-adf946459d1a', 'D', 'Membiarkannya karena yang penting pekerjaan selesai.', 3), ('c25669c7-f4bc-5e40-9879-24bd27e3168f', 'b389d34a-c94e-522f-b6e4-adf946459d1a', 'E', 'Langsung menyampaikan kepada atasan bahwa itu hasil kerja saya disertai bukti.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('b389d34a-c94e-522f-b6e4-adf946459d1a', 'Respons paling ideal adalah opsi C (skor 5). Urutan skor: A = 1, B = 2, C = 5, D = 3, E = 4. Indikator yang diukur: integritas (Profesionalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('7407bc74-f3ed-5da7-936c-b0844294b7eb', 'TKP-0044', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Profesionalisme', 'Kontribusi terhadap organisasi', 'sedang', 'Anda diminta mendadak menggantikan rekan yang sakit untuk presentasi di depan pimpinan satu jam lagi. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('2784537c-6be0-5d1e-b0a3-dab3e225be21', '7407bc74-f3ed-5da7-936c-b0844294b7eb', 'A', 'Menerima, segera mempelajari materi dan berkoordinasi dengan rekan tersebut, lalu presentasi sebaik mungkin.', 5), ('407612e7-beb9-5f7c-be4f-b02a889ff2f3', '7407bc74-f3ed-5da7-936c-b0844294b7eb', 'B', 'Menolak karena tidak siap.', 1), ('e4641950-f4e3-5bf0-ac9d-cac99eb5dc39', '7407bc74-f3ed-5da7-936c-b0844294b7eb', 'C', 'Menerima dan hanya membacakan isi slide.', 2), ('b892e2b2-ecc7-5e59-a245-1fb5514053f7', '7407bc74-f3ed-5da7-936c-b0844294b7eb', 'D', 'Meminta agar presentasi ditunda.', 3), ('ea665096-3091-523f-bdf7-c48609c6d923', '7407bc74-f3ed-5da7-936c-b0844294b7eb', 'E', 'Menerima dan meminta rekan lain mendampingi.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('7407bc74-f3ed-5da7-936c-b0844294b7eb', 'Respons paling ideal adalah opsi A (skor 5). Urutan skor: A = 5, B = 1, C = 2, D = 3, E = 4. Indikator yang diukur: kontribusi terhadap organisasi (Profesionalisme).') on conflict (question_id) do nothing;
insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ('18f281d1-cbbf-596f-bbaf-c36965efd43e', 'TKP-0045', 'a38c55f6-192e-5b8d-8251-d86d5af287bd', 'TKP', 'Profesionalisme', 'Akuntabilitas', 'sedang', 'Pertengahan tahun, Anda memperkirakan target kinerja unit tidak akan tercapai karena kendala anggaran. Sikap Anda ………', null) on conflict (id) do nothing;
insert into public.answer_options (id, question_id, label, option_text, weight) values ('92b9c6c6-bfcd-5928-991a-b18f35f91a75', '18f281d1-cbbf-596f-bbaf-c36965efd43e', 'A', 'Diam saja dan menunggu evaluasi akhir tahun.', 1), ('8680b894-eb0e-5c5f-9cd7-1cf81ed0e518', '18f281d1-cbbf-596f-bbaf-c36965efd43e', 'B', 'Menurunkan kualitas pekerjaan agar target angka tercapai.', 2), ('bc1c8e36-fb11-58fa-b4c4-aaef81b87bcb', '18f281d1-cbbf-596f-bbaf-c36965efd43e', 'C', 'Melaporkannya pada akhir tahun.', 3), ('b403e8e7-c45a-5a60-892a-c061d75dcef7', '18f281d1-cbbf-596f-bbaf-c36965efd43e', 'D', 'Melaporkannya sejak dini kepada atasan disertai analisis kendala dan alternatif solusi.', 5), ('61e52735-25d4-5bc8-b0e5-6ae8b581be98', '18f281d1-cbbf-596f-bbaf-c36965efd43e', 'E', 'Melaporkannya sejak dini kepada atasan.', 4) on conflict (id) do nothing;
insert into public.explanations (question_id, content) values ('18f281d1-cbbf-596f-bbaf-c36965efd43e', 'Respons paling ideal adalah opsi D (skor 5). Urutan skor: A = 1, B = 2, C = 3, D = 5, E = 4. Indikator yang diukur: akuntabilitas (Profesionalisme).') on conflict (question_id) do nothing;
insert into public.exam_packages (id, title, description, exam_kind, category_id, mode, need_type, duration_minutes, duration_netra_minutes) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'Simulasi SKD CPNS 2026 – Paket 1', '110 soal sesuai KepmenPANRB 674/2026: 30 TWK, 35 TIU, 45 TKP.', 'SKD', (select id from public.exam_categories where code = 'SKD'), 'simulasi', 'umum', 100, 130) on conflict (id) do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '2b6d4719-df58-5266-9c37-940204cd388d', 1) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '62e57a51-14a1-586c-9418-3e6ca697adfd', 2) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '613b9bb7-56cd-5798-a954-240c493ef13a', 3) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '20f873b1-9244-5e1b-9f0b-79407dd1484d', 4) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'e9d40020-45a7-5a27-be32-8c3923d01917', 5) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 6) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '2ec39230-2332-50ac-b766-1cdccfa1fc69', 7) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '022aa5fd-ef87-51f5-a30f-eb472115b929', 8) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '575fd329-e774-5ab0-90d9-109642a41e85', 9) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '210d8dcb-f06e-5679-8fe6-d5e254a18038', 10) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'df628c94-b7d1-5a2e-a891-f59192c9e947', 11) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '4bb0e46c-c129-5d07-a454-55ce04dd1024', 12) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'df6b356e-1a12-5b65-9c9f-498e61f80a01', 13) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'a05bf30f-8fb2-5772-a5fc-6b6735b89107', 14) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '515ca1af-e5d8-5634-ab8d-01b36442cb35', 15) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 16) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '333567e1-2808-53c6-9bb8-bf56c12d9e6d', 17) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '0e751396-d806-5ac6-bbab-4a4624006f54', 18) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '76d37170-5f9f-57cb-bbd3-e76970a913b0', 19) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '32eab06c-9461-586e-96a4-cf06bbdc8d6e', 20) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '93d40cf4-516e-57df-a5e3-96d2afa0a503', 21) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '8b0a2999-529a-5867-bf9f-ee56d7d13376', 22) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '26188dd3-0c14-567d-9318-5d56ebfa1e99', 23) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 24) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 25) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '2e7a0533-092a-5671-92e9-29568aed879d', 26) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '80822cc9-8e96-54ac-953a-86b008615f6e', 27) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 28) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 29) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '10bfa2a9-0f79-5056-a945-75c60db771f5', 30) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'fb636460-8dfb-5409-b10e-186283f6bdd2', 31) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 32) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '1e7289ab-d436-5363-8ad4-32e00ffe40f0', 33) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 34) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'ef8036b4-6bde-53b3-b975-fabce8e29e49', 35) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 36) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '85d0f354-ccce-5440-a79c-48f542ea1f58', 37) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'a3f22671-3122-5a71-a413-6821921c3644', 38) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '6eb5e46e-e168-57a6-9ed8-37b419ea4185', 39) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '19f82214-3618-5514-b2d0-25bdef373a43', 40) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 41) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '25c98d0f-4281-5c23-afa7-492218503ef9', 42) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '7ca75a96-1a0d-549b-ad43-f6681424edb8', 43) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '5990091a-b623-5cc0-9571-4e7b7d3cbe8e', 44) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '61abd1a7-fcd6-570b-8ed1-1b441bed18bf', 45) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'ea861a5d-f50e-514d-8342-858d5c20248e', 46) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '45043bdb-e002-5f35-a589-ecfeb93ac3ac', 47) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '46d7d044-aa0c-510e-9f45-a953682a2c48', 48) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', 49) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '23b01356-3dcd-58a3-b4e6-61aa43b34502', 50) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'ad3a4e9d-2399-58f9-9987-d6162235292e', 51) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '868890bd-40ca-5230-a56d-befc2283b61a', 52) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'ede6ded0-8623-5dcb-8b4f-f415c4218497', 53) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 54) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '8f3956e7-759e-5f08-98db-1225db2d45d0', 55) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'b2bbe037-1fc9-56ca-ad75-56510dea5a78', 56) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'c2ae4457-a8a7-5920-8af3-d373af016937', 57) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '66896ecd-1c77-5a78-ab92-7fc25a2afa18', 58) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '1898f600-9c77-58d7-9faf-de817577bbc0', 59) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '48c9a590-4243-5af9-99bc-ad3032614b1d', 60) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'e4a3cda5-015e-5f8c-a909-3c433ccf3865', 61) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'cea24011-24b7-5da4-9247-9e8fb58b5616', 62) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '238928e9-7642-58c5-8336-e743e49f9a84', 63) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '324740eb-bb1f-537b-8774-a9927ff215d8', 64) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '20457ddc-16be-5337-8641-f87333a958a2', 65) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 66) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'e24ec56b-9b19-577b-a71f-63f0eff3947e', 67) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'a2d132d3-add0-54e1-811b-6573aadf8c3e', 68) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'e4e84e88-f533-5608-a4ed-c8d4fa625261', 69) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '70c9af0b-68e7-52f9-8f22-8c2344d69101', 70) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 71) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '228737fc-1b10-5d4b-9beb-9691a83aae1b', 72) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '0a204588-a6af-59e9-aa4d-271df1b8db90', 73) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 74) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '11a25aee-f2fe-5426-8e0b-855863b978f5', 75) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '7e3c0209-cdc9-594f-b420-a41717001e97', 76) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '65276251-2729-5f7c-801d-48a883335e37', 77) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 78) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'b0770127-a5ab-5a82-9e51-cab202dafaa6', 79) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'c459212b-c302-5638-8896-c6c8cd66e32a', 80) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 81) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 82) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'efdae42a-74b8-569b-b127-4012a193ea1b', 83) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '5e13d357-5388-5de8-b640-fcfaab062fa2', 84) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '8219f11b-a707-5f9f-9f92-205f90ee6fd6', 85) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '6f5ad826-5046-5d4b-97ea-63c8a495832c', 86) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'c287dd80-2efa-5854-8348-938a40f0c563', 87) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '3cf57084-259b-51b9-a2f3-c5b3f126d00d', 88) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'a1b7cb9b-d4be-583a-93ce-85378205042c', 89) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 90) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 91) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 92) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'acdc23bd-d8c7-504a-9722-57339cecf775', 93) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '3ee293ba-6a14-5934-9ed1-251faef2bf13', 94) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 95) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '19767b76-510c-52e9-a6d5-87fdfcc8838a', 96) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '1edd4187-b0d8-5c75-b14b-f745db80f8fa', 97) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '92e9953d-0c58-57db-9989-084ec8c92941', 98) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 99) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '8c5970b3-930e-5f33-bfc7-caed5ca1443b', 100) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 101) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'e5fde197-8744-56fb-8b47-8fd6f8bd840a', 102) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'c8346928-9a87-5182-b8be-16aa1fd23cd1', 103) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'b3580f43-fbea-5559-ba31-d39df6ebc98b', 104) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'ffe169ed-4372-557f-8165-8ebce291f0de', 105) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '0eff8087-5a11-576f-8f41-48de6ce9546b', 106) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '8a1e3918-070c-5c4a-9eff-089cb6930a7b', 107) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', 'b389d34a-c94e-522f-b6e4-adf946459d1a', 108) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '7407bc74-f3ed-5da7-936c-b0844294b7eb', 109) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '18f281d1-cbbf-596f-bbaf-c36965efd43e', 110) on conflict do nothing;
insert into public.exam_packages (id, title, description, exam_kind, category_id, mode, need_type, duration_minutes, duration_netra_minutes) values ('4a687a72-9641-5792-aeef-810ee4fea49e', 'Latihan TWK – 30 Soal', 'Latihan per materi TWK dengan pembahasan.', 'SKD', (select id from public.exam_categories where code = 'SKD'), 'latihan', 'umum', 30, null) on conflict (id) do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '2b6d4719-df58-5266-9c37-940204cd388d', 1) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '62e57a51-14a1-586c-9418-3e6ca697adfd', 2) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '613b9bb7-56cd-5798-a954-240c493ef13a', 3) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '20f873b1-9244-5e1b-9f0b-79407dd1484d', 4) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', 'e9d40020-45a7-5a27-be32-8c3923d01917', 5) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', 'e21622bb-e8fc-5cb0-9468-4ecb0eea72c0', 6) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '2ec39230-2332-50ac-b766-1cdccfa1fc69', 7) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '022aa5fd-ef87-51f5-a30f-eb472115b929', 8) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '575fd329-e774-5ab0-90d9-109642a41e85', 9) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '210d8dcb-f06e-5679-8fe6-d5e254a18038', 10) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', 'df628c94-b7d1-5a2e-a891-f59192c9e947', 11) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '4bb0e46c-c129-5d07-a454-55ce04dd1024', 12) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', 'df6b356e-1a12-5b65-9c9f-498e61f80a01', 13) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', 'a05bf30f-8fb2-5772-a5fc-6b6735b89107', 14) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '515ca1af-e5d8-5634-ab8d-01b36442cb35', 15) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '706fa3cf-4c19-5c99-b5d7-6c621e8fcec1', 16) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '333567e1-2808-53c6-9bb8-bf56c12d9e6d', 17) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '0e751396-d806-5ac6-bbab-4a4624006f54', 18) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '76d37170-5f9f-57cb-bbd3-e76970a913b0', 19) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '32eab06c-9461-586e-96a4-cf06bbdc8d6e', 20) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '93d40cf4-516e-57df-a5e3-96d2afa0a503', 21) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '8b0a2999-529a-5867-bf9f-ee56d7d13376', 22) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '26188dd3-0c14-567d-9318-5d56ebfa1e99', 23) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '6d90f9ca-1cdb-5310-a74b-48d5518b45ed', 24) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', 'a923e01c-231f-5e5f-9420-d4f4c85dcd5e', 25) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '2e7a0533-092a-5671-92e9-29568aed879d', 26) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '80822cc9-8e96-54ac-953a-86b008615f6e', 27) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '2fa5325a-85e9-5a48-b2c2-e720abfa7e49', 28) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', 'ae9caa45-0c04-54cd-b27d-4ee55a3e1c9e', 29) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('4a687a72-9641-5792-aeef-810ee4fea49e', '10bfa2a9-0f79-5056-a945-75c60db771f5', 30) on conflict do nothing;
insert into public.exam_packages (id, title, description, exam_kind, category_id, mode, need_type, duration_minutes, duration_netra_minutes) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'Latihan TIU – 35 Soal', 'Latihan per materi TIU dengan pembahasan.', 'SKD', (select id from public.exam_categories where code = 'SKD'), 'latihan', 'umum', 40, null) on conflict (id) do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'fb636460-8dfb-5409-b10e-186283f6bdd2', 1) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'b40d570f-a9e3-506b-ae1c-ead2dfd221ba', 2) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '1e7289ab-d436-5363-8ad4-32e00ffe40f0', 3) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '6cb67c24-ca37-5242-98cb-0ee4ef27a81b', 4) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'ef8036b4-6bde-53b3-b975-fabce8e29e49', 5) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '6f8d5def-bd98-5ce6-865a-ffaf2fa44a83', 6) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '85d0f354-ccce-5440-a79c-48f542ea1f58', 7) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'a3f22671-3122-5a71-a413-6821921c3644', 8) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '6eb5e46e-e168-57a6-9ed8-37b419ea4185', 9) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '19f82214-3618-5514-b2d0-25bdef373a43', 10) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'f7aa4790-6141-5f09-b40d-6e9ea5e28b87', 11) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '25c98d0f-4281-5c23-afa7-492218503ef9', 12) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '7ca75a96-1a0d-549b-ad43-f6681424edb8', 13) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '5990091a-b623-5cc0-9571-4e7b7d3cbe8e', 14) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '61abd1a7-fcd6-570b-8ed1-1b441bed18bf', 15) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'ea861a5d-f50e-514d-8342-858d5c20248e', 16) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '45043bdb-e002-5f35-a589-ecfeb93ac3ac', 17) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '46d7d044-aa0c-510e-9f45-a953682a2c48', 18) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '90403f21-cec3-5b6f-92e7-7c5f57bb1e1a', 19) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '23b01356-3dcd-58a3-b4e6-61aa43b34502', 20) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'ad3a4e9d-2399-58f9-9987-d6162235292e', 21) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '868890bd-40ca-5230-a56d-befc2283b61a', 22) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'ede6ded0-8623-5dcb-8b4f-f415c4218497', 23) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '9ff1bf4b-4a9a-5f03-8594-7c60155b60af', 24) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '8f3956e7-759e-5f08-98db-1225db2d45d0', 25) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'b2bbe037-1fc9-56ca-ad75-56510dea5a78', 26) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'c2ae4457-a8a7-5920-8af3-d373af016937', 27) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '66896ecd-1c77-5a78-ab92-7fc25a2afa18', 28) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '1898f600-9c77-58d7-9faf-de817577bbc0', 29) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '48c9a590-4243-5af9-99bc-ad3032614b1d', 30) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'e4a3cda5-015e-5f8c-a909-3c433ccf3865', 31) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', 'cea24011-24b7-5da4-9247-9e8fb58b5616', 32) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '238928e9-7642-58c5-8336-e743e49f9a84', 33) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '324740eb-bb1f-537b-8774-a9927ff215d8', 34) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('214e268c-c150-57a5-85b5-2c3b082404f9', '20457ddc-16be-5337-8641-f87333a958a2', 35) on conflict do nothing;
insert into public.exam_packages (id, title, description, exam_kind, category_id, mode, need_type, duration_minutes, duration_netra_minutes) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'Latihan TKP – 45 Soal', 'Latihan per materi TKP dengan pembahasan.', 'SKD', (select id from public.exam_categories where code = 'SKD'), 'latihan', 'umum', 40, null) on conflict (id) do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'fb19f990-3034-5dce-b4bd-ea4ceb8b3e48', 1) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'e24ec56b-9b19-577b-a71f-63f0eff3947e', 2) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'a2d132d3-add0-54e1-811b-6573aadf8c3e', 3) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'e4e84e88-f533-5608-a4ed-c8d4fa625261', 4) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '70c9af0b-68e7-52f9-8f22-8c2344d69101', 5) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'b4191bc0-52ec-527f-ab9d-ac7ac15f4a1b', 6) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '228737fc-1b10-5d4b-9beb-9691a83aae1b', 7) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '0a204588-a6af-59e9-aa4d-271df1b8db90', 8) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '6bdbd7ee-5144-5b24-9ba5-9d690f4ce9e3', 9) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '11a25aee-f2fe-5426-8e0b-855863b978f5', 10) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '7e3c0209-cdc9-594f-b420-a41717001e97', 11) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '65276251-2729-5f7c-801d-48a883335e37', 12) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '8ea4df1f-6b29-548e-9b0c-b71dd9e393a4', 13) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'b0770127-a5ab-5a82-9e51-cab202dafaa6', 14) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'c459212b-c302-5638-8896-c6c8cd66e32a', 15) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '53b0f3b2-4e73-59ab-b91b-f9eb79eeceed', 16) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'fcfcbe8d-07e2-59e8-aa88-809e664d1e0b', 17) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'efdae42a-74b8-569b-b127-4012a193ea1b', 18) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '5e13d357-5388-5de8-b640-fcfaab062fa2', 19) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '8219f11b-a707-5f9f-9f92-205f90ee6fd6', 20) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '6f5ad826-5046-5d4b-97ea-63c8a495832c', 21) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'c287dd80-2efa-5854-8348-938a40f0c563', 22) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '3cf57084-259b-51b9-a2f3-c5b3f126d00d', 23) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'a1b7cb9b-d4be-583a-93ce-85378205042c', 24) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'c425f39e-bdcc-5ed3-a1c6-5c5768da4eaf', 25) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'a01f837e-c29e-5ccf-b0e9-bc3ddb8d89c1', 26) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '7f33fac4-fe1c-5b79-9f7a-2ef023a72d21', 27) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'acdc23bd-d8c7-504a-9722-57339cecf775', 28) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '3ee293ba-6a14-5934-9ed1-251faef2bf13', 29) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'b1075b86-6ff5-5994-a8aa-6ffd93251e3c', 30) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '19767b76-510c-52e9-a6d5-87fdfcc8838a', 31) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '1edd4187-b0d8-5c75-b14b-f745db80f8fa', 32) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '92e9953d-0c58-57db-9989-084ec8c92941', 33) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '88d1f35b-eb7c-5e1e-89b3-915c6aeea565', 34) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '8c5970b3-930e-5f33-bfc7-caed5ca1443b', 35) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '9e0abcdf-4f50-5bd6-825f-10b661b7c4fd', 36) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'e5fde197-8744-56fb-8b47-8fd6f8bd840a', 37) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'c8346928-9a87-5182-b8be-16aa1fd23cd1', 38) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'b3580f43-fbea-5559-ba31-d39df6ebc98b', 39) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'ffe169ed-4372-557f-8165-8ebce291f0de', 40) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '0eff8087-5a11-576f-8f41-48de6ce9546b', 41) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '8a1e3918-070c-5c4a-9eff-089cb6930a7b', 42) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', 'b389d34a-c94e-522f-b6e4-adf946459d1a', 43) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '7407bc74-f3ed-5da7-936c-b0844294b7eb', 44) on conflict do nothing;
insert into public.package_questions (package_id, question_id, position) values ('d3cbccdc-c691-522a-8119-f5b2ba9df45e', '18f281d1-cbbf-596f-bbaf-c36965efd43e', 45) on conflict do nothing;
update public.exam_packages set is_published = true where id in ('3351985d-c1ac-5d5f-8759-fd8feda1366f', '4a687a72-9641-5792-aeef-810ee4fea49e', '214e268c-c150-57a5-85b5-2c3b082404f9', 'd3cbccdc-c691-522a-8119-f5b2ba9df45e');

commit;
