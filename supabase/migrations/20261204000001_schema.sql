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
