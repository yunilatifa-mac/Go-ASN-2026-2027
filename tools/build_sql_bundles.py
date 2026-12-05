"""Menggabungkan migrasi + seed menjadi file siap tempel di Supabase SQL Editor.

Keluaran (folder supabase/tempel_di_sql_editor/):
  1_struktur.sql   – bersihkan sisa percobaan, skema tabel, fungsi
  2_keamanan.sql   – RLS, konfigurasi resmi Kepmen 674/2026, storage
  3_soal.sql       – 110 soal + paket
Setiap file satu transaksi: bila gagal, tidak ada yang tersimpan setengah jadi.
Bila langkah 2 atau 3 gagal, ulangi mulai dari file 1.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
M = ROOT / "supabase" / "migrations"
OUT = ROOT / "supabase" / "tempel_di_sql_editor"
OUT.mkdir(exist_ok=True)
schema, funcs, rls, storage = [(M / f).read_text() for f in [
    "20261204000001_schema.sql", "20261204000002_functions.sql",
    "20261204000003_rls_and_config.sql", "20261204000004_storage.sql"]]
shared = (M / "20261205000005_shared_codes.sql").read_text() + "\n" + (M / "20261205000006_service_role_grants.sql").read_text()
fn_names = sorted(set(re.findall(r"create or replace function public\.(\w+)", schema + funcs + shared)))

reset = ["-- Bersihkan sisa percobaan sebelumnya (aman untuk proyek baru).",
         *[f'drop policy if exists "{n}" on storage.objects;' for n in re.findall(r'create policy "([^"]+)"', storage)],
         *[f"drop table if exists public.{t} cascade;" for t in [
             "registration_codes", "leaderboard", "exam_results", "student_answers", "exam_sessions", "package_questions", "explanations",
             "answer_options", "questions", "question_banks", "exam_packages", "exam_categories", "access_codes",
             "students", "teachers", "user_roles", "profiles", "score_settings", "exam_rules", "passing_grade_settings"]],
         *[f"drop function if exists public.{f} cascade;" for f in fn_names],
         *[f"drop type if exists public.{t} cascade;" for t in [
             "app_role", "need_type", "exam_kind", "package_mode", "subtest", "difficulty", "session_status"]]]

seed = (ROOT / "supabase" / "seed.sql").read_text().replace("begin;\n", "", 1).rsplit("commit;", 1)[0]


def write(name, title, parts):
    text = "\n".join([f"-- GO ASN 2026 – {title}",
                      "-- Supabase > SQL Editor > New query (kosong) > tempel SELURUH isi file ini > Run.",
                      "begin;", "", *parts, "", "commit;", f"-- Selesai: {name}", ""])
    (OUT / name).write_text(text)
    return text


a = write("1_struktur.sql", "BAGIAN 1 dari 3: struktur dan fungsi", reset + ["", schema, funcs])
b = write("2_keamanan.sql", "BAGIAN 2 dari 3: keamanan, aturan Kepmen 674/2026, penyimpanan gambar", [rls, storage, shared])
c = write("3_soal.sql", "BAGIAN 3 dari 3: 110 soal dan paket", [seed])
(ROOT / "supabase" / "goasn_semua_dalam_satu.sql").write_text(
    "\n".join(["-- GO ASN 2026 – SEMUA DALAM SATU FILE", "begin;", *reset, schema, funcs, rls, storage, shared, seed, "commit;", ""]))
for n, t in (("1_struktur.sql", a), ("2_keamanan.sql", b), ("3_soal.sql", c)):
    print(f"{n}: {len(t) // 1024} KB, {t.count(chr(10))} baris")
