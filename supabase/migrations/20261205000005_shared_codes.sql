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
