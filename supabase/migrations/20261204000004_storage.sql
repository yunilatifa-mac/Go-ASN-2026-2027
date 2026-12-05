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
