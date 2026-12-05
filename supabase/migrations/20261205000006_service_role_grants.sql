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
