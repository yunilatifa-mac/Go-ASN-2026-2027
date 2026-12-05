-- =====================================================================
-- GO ASN 2026 – Migrasi 7: Target instansi/jabatan peserta & peta SKB
-- KepmenPANRB 674/2026 Lampiran I huruf G: SKB CAT 80 soal (dominan
-- perhitungan) / 100 soal, 90 menit (120 menit netra), benar 5.
-- Materi SKB disusun instansi pembina jabatan fungsional.
-- =====================================================================

create table if not exists public.skb_jabatan (
  kode            text primary key check (kode ~ '^[A-Z0-9_]{2,30}$'),
  nama            text not null,
  kategori_code   text not null default 'SKB_TEKNIS',
  pembina         text not null,
  jumlah_soal     int  not null check (jumlah_soal in (80, 100)),
  dominan_hitung  boolean not null default false,
  ringkasan       text,
  instansi_umum   text[] not null default '{}',
  materi          jsonb not null default '[]'::jsonb,   -- [{nama, porsi, topik[]}]
  tips            text[] not null default '{}',
  urutan          int not null default 0,
  created_at      timestamptz not null default now(),
  constraint jumlah_sesuai_jenis check ((dominan_hitung and jumlah_soal = 80) or (not dominan_hitung and jumlah_soal = 100))
);

alter table public.exam_packages add column if not exists jabatan_kode text references public.skb_jabatan (kode) on delete set null;
create index if not exists exam_packages_jabatan_idx on public.exam_packages (jabatan_kode);

alter table public.students add column if not exists target_instansi   text;
alter table public.students add column if not exists target_jabatan    text references public.skb_jabatan (kode) on delete set null;
alter table public.students add column if not exists target_formasi    text;
alter table public.students add column if not exists target_updated_at timestamptz;

alter table public.skb_jabatan enable row level security;
grant select on public.skb_jabatan to authenticated;
grant all on public.skb_jabatan to service_role;
grant insert, update, delete on public.skb_jabatan to authenticated;

drop policy if exists skb_jabatan_read on public.skb_jabatan;
create policy skb_jabatan_read on public.skb_jabatan for select to authenticated using (true);
drop policy if exists admin_all on public.skb_jabatan;
create policy admin_all on public.skb_jabatan for all to authenticated
  using (public.is_super_admin()) with check (public.is_super_admin());

-- Peserta menyimpan target instansi, jabatan, dan formasi miliknya sendiri
create or replace function public.set_my_target(p_instansi text, p_jabatan text, p_formasi text)
returns void language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  select id into v_id from public.students where user_id = auth.uid();
  if v_id is null then raise exception 'Hanya peserta yang dapat menyimpan target formasi' using errcode = '42501'; end if;
  if p_jabatan is not null and p_jabatan <> '' and not exists (select 1 from public.skb_jabatan where kode = p_jabatan) then
    raise exception 'Jabatan tidak dikenal';
  end if;
  update public.students
     set target_instansi   = nullif(left(trim(coalesce(p_instansi, '')), 150), ''),
         target_jabatan    = nullif(p_jabatan, ''),
         target_formasi    = nullif(left(trim(coalesce(p_formasi, '')), 200), ''),
         target_updated_at = now()
   where id = v_id;
end $$;

revoke all on function public.set_my_target(text, text, text) from public, anon;
grant execute on function public.set_my_target(text, text, text) to authenticated;
