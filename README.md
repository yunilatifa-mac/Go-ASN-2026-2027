# GO ASN 2026 – Platform Simulasi CAT CPNS

> Persiapkan Dirimu, Raih Karier ASN Impianmu!

Aplikasi web simulasi CAT SKD dan SKB CPNS dengan tiga peran: **Super Admin**, **Guru/Mentor**, dan **Peserta**.
Jumlah soal, durasi, pembobotan, dan nilai ambang batas mengikuti **KepmenPANRB Nomor 674 Tahun 2026**
(ditetapkan 20 November 2026). Teknologi: React, TypeScript, Tailwind CSS, Supabase (PostgreSQL, Auth, Row Level Security, Storage, Edge Function).

---

## 1. Ketentuan resmi yang diterapkan

| Ketentuan | Nilai | Sumber (Kepmen 674/2026) |
|---|---|---|
| Soal SKD | TWK 30, TIU 35, TKP 45 (110) | Lamp. I huruf F angka 3 |
| Bobot TWK/TIU | benar 5, salah/kosong 0 | Lamp. I huruf F angka 4a |
| Bobot TKP | pilihan 1–5, kosong 0 | Lamp. I huruf F angka 4b |
| Nilai maksimal | TWK 150, TIU 175, TKP 225, total 550 | Lamp. I huruf F angka 5 |
| Durasi SKD | 100 menit; 130 menit bagi netra pada kebutuhan disabilitas | Lamp. I huruf F angka 2 |
| Ambang batas umum | TWK 65, TIU 80, TKP 166 | Lamp. II huruf B |
| Cum laude & diaspora | total ≥ 311 dan TIU ≥ 85 | Lamp. II huruf C angka 1 |
| Disabilitas & Papua | total ≥ 286 dan TIU ≥ 60 | Lamp. II huruf C angka 2 |
| Olahragawan berprestasi | nilai terendah pelamar kategori tersebut (tidak dapat ditentukan dalam simulasi) | Lamp. II huruf C angka 3 |
| SKB | 80 soal (dominan perhitungan) / 100 soal; benar 5; 90 menit (120 netra) | Lamp. I huruf G angka 3–5 |
| Bonus SKB KDKMP/KNMP | TPK ≥ 120 → +10% nilai maksimal SKB, nilai akhir ≤ maksimal | Lamp. I huruf G angka 6–7 |
| Kisi-kisi TIU 2026 | Verbal: silogisme, penalaran induktif, analitis · Numerik: berhitung, deret, perbandingan kuantitatif, soal cerita · Figural: serial, analogi, penalaran matriks | Lamp. I huruf F angka 1b |

Semua angka disimpan di tabel `score_settings`, `exam_rules`, dan `passing_grade_settings`. Super admin dapat mengubahnya
di menu **Pengaturan Ujian** (disertai tombol "Kembalikan ke ketentuan resmi"). Status "memenuhi ambang batas" selalu
disertai catatan bahwa itu bukan kelulusan seleksi.

## 2. Fitur utama

- **Peserta** – login dengan nama lengkap + kode akses; dashboard (total simulasi, nilai tertinggi/rata-rata/terakhir, grafik perkembangan,
  perbandingan TWK/TIU/TKP, kompetensi terkuat & terlemah, ranking); paket simulasi SKD, latihan per materi, dan SKB; halaman ujian ala CAT BKN
  (timer server, navigasi nomor, ragu-ragu, simpan otomatis, peringatan 10 & 5 menit, selesai otomatis, pemulihan sesi dan jawaban saat offline);
  hasil lengkap dengan passing grade tiap kategori, analisis kompetensi, rekomendasi, dan pembahasan; riwayat; ranking.
- **Guru/Mentor** – hanya melihat peserta bimbingannya: dashboard, analisis per kompetensi, materi kelemahan, riwayat, ranking, unduh rekap CSV.
- **Super Admin** – statistik platform; kelola guru & peserta (tambah, ubah, hapus, impor CSV); buat/aktifkan/nonaktifkan/buat ulang kode akses;
  paket SKD/SKB (jenis kebutuhan, durasi, 80/100 soal, bonus TPK, acak soal, pembahasan) dengan validasi ketentuan sebelum terbit;
  bank soal (ID unik, materi/submateri, tingkat kesulitan, gambar, kunci/bobot TKP, pembahasan); impor/ekspor soal CSV; hasil & laporan CSV; leaderboard; pengaturan ujian.

## 3. Keamanan

- Penilaian dihitung di database (`_finalize_session`, fungsi `security definer`); browser tidak dapat menulis nilai (RLS menolak).
- Peserta tidak pernah menerima bobot/kunci sebelum selesai: soal dikirim lewat `get_exam_session()` tanpa bobot, kunci & pembahasan lewat `get_result_review()` setelah ujian selesai.
- Timer memakai jam server (`deadline_at`); jawaban setelah waktu habis (+20 detik toleransi jaringan) ditolak dan sesi ditutup otomatis.
- RLS: guru hanya membaca peserta & hasil miliknya; peserta hanya datanya sendiri; tabel soal, kunci, pembahasan, dan kode akses hanya untuk super admin.
- Kode akses nonaktif/kedaluwarsa langsung memutus akses (dicek di setiap kebijakan RLS) dan akun diblokir di Auth.
- Pendaftaran mandiri dimatikan; akun dibuat oleh super admin melalui Edge Function `admin-users` (memakai service role di server).

## 4. Struktur proyek

```
supabase/
  migrations/   0001 skema (17 tabel wajib + package_questions, exam_rules)
                0002 fungsi peran, ujian, penilaian, leaderboard
                0003 RLS + konfigurasi resmi Kepmen 674/2026
                0004 bucket gambar soal (Storage)
  seed.sql      bank soal awal 110 soal SKD + 1 paket simulasi + 3 paket latihan
  functions/admin-users/   Edge Function manajemen akun & kode akses
src/            aplikasi React (pages/peserta, pages/guru, pages/admin, pages/shared)
public/soal/    gambar soal figural bank soal awal
seed/questions_skd_2026.json   bank soal awal dalam JSON
tools/          generator seed, generator gambar figural, uji otomatis
```

## 5. Memasang di Supabase

1. **Buat proyek** di <https://supabase.com> lalu catat *Project URL*, *anon key*, dan *project ref*.
2. **Jalankan migrasi.** Pilih salah satu:
   - Supabase CLI: `npm i -g supabase`, `supabase login`, `supabase link --project-ref <ref>`, lalu `supabase db push`.
   - Atau buka **SQL Editor** dan jalankan tiga file di `supabase/tempel_di_sql_editor/` berurutan: `1_struktur.sql`, `2_keamanan.sql`, `3_soal.sql` (masing-masing di *New query* yang kosong). Bila salah satu gagal, ulangi dari file 1.
3. **Bank soal awal** sudah ikut di `3_soal.sql`. (Bila memakai CLI, jalankan `supabase/seed.sql`.)
4. **Deploy Edge Function**: `supabase functions deploy admin-users`.
   Opsional: `supabase secrets set PARTICIPANT_EMAIL_DOMAIN=peserta.domainanda.id` (domain email teknis akun peserta; tidak ada email yang dikirim).
5. **Matikan pendaftaran mandiri**: Authentication → Providers → Email → nonaktifkan *Allow new users to sign up*.
6. **Buat super admin pertama**: Authentication → Users → *Add user* (email + kata sandi, centang *Auto confirm*), lalu di SQL Editor:
   ```sql
   select public.make_super_admin('admin@domainanda.id', 'Nama Super Admin');
   ```
7. **(Opsional)** Aktifkan ekstensi `pg_cron` lalu jadwalkan penutupan sesi kedaluwarsa:
   ```sql
   select cron.schedule('goasn-finalize-expired', '* * * * *', $$select public.finalize_expired_sessions()$$);
   ```
   Tanpa ini pun sesi kedaluwarsa tetap dinilai otomatis saat peserta membuka kembali paket atau halaman ujian.

## 6. Menjalankan aplikasi

```bash
cp .env.example .env        # isi VITE_SUPABASE_URL dan VITE_SUPABASE_ANON_KEY
npm install
npm run dev                 # http://localhost:5173
npm run build               # hasil di dist/
```

**Deploy**: unggah ke Vercel/Netlify (Build: `npm run build`, Output: `dist`, isi kedua variabel lingkungan).
`vercel.json` dan `public/_redirects` sudah menangani rute SPA. Tambahkan domain produksi ke Authentication → URL Configuration.

## 7. Alur penggunaan pertama

1. Masuk sebagai super admin (tab **Admin / Guru**).
2. **Pengguna & Kode Akses** → tambah guru, lalu tambah peserta (atau impor CSV). Kode akses muncul dan dapat diunduh.
3. **Paket Soal** → paket "Simulasi SKD CPNS 2026 – Paket 1" sudah terbit dari seed. Untuk paket baru: buat paket → pilih soal / *Isi otomatis sesuai ketentuan* → aktifkan *Terbit*.
4. Peserta masuk dengan nama lengkap + kode akses dan mulai simulasi.

## 8. Format impor CSV

**Soal** (`Impor Soal`, template dapat diunduh): `id, kategori, materi, submateri, kesulitan, pertanyaan, gambar_url, opsi_a..opsi_e, kunci, bobot_a..bobot_e, pembahasan`.
TWK/TIU/SKB memakai `kunci` (A–E); TKP memakai `bobot_a..bobot_e` (1–5, berbeda satu sama lain). SKB boleh 4 pilihan (A–D).

**Peserta** (`Pengguna → Impor peserta`): `nama, nomor_peserta, kelompok, email_guru, netra, kdkmp_knmp, nilai_tpk`.

## 9. Pengujian yang sudah dijalankan

- `tools/test/flow_test.sql` – uji database: login peserta, kerahasiaan kunci, penilaian (TWK/TIU benar-salah, TKP berbobot, kosong = 0),
  ambang batas semua kategori, validasi jumlah soal, SKB 80 soal + bonus TPK dengan batas maksimal, durasi netra, sesi kedaluwarsa, RLS guru & peserta,
  penolakan manipulasi nilai.
- `tools/test/api_test.mjs` – 34 uji melalui PostgREST (mesin API Supabase) dengan token per peran, memakai query yang sama dengan frontend.
- `tools/test/ui_screens.py` – alur peserta, admin, dan guru di Chrome headless (desktop & ponsel).

Menjalankan ulang (butuh Postgres lokal port 5499 dan biner PostgREST): `bash tools/test/run_all.sh`.
Bank soal awal dibangun ulang dengan `npm run seed:build`.

## 10. Catatan

- Ini platform simulasi, bukan sistem resmi BKN. Fakta pada soal TWK (pasal, undang-undang) sebaiknya ditinjau ulang oleh tim materi sebelum dipakai luas.
- Fitur pembayaran belum termasuk; struktur paket dan kode akses (masa berlaku) sudah siap dijadikan dasar produk berbayar.
- Uji Edge Function `admin-users` memerlukan proyek Supabase sungguhan (tidak tercakup uji lokal).

## 11. Kode akses bersama (peserta mendaftar sendiri)

Menu **Pengguna & Kode Akses → Kode bersama** membuat satu kode (misalnya `GOASN2026`) untuk banyak peserta.
Peserta membuka tab **Peserta**, mengetik nama lengkap + kode bersama; bila nama itu belum terdaftar pada kode tersebut,
akun dibuat otomatis oleh Edge Function `participant-login` (deploy dengan *Verify JWT* nonaktif). Masuk berikutnya cukup
dengan nama yang sama. Kode bersama dapat diberi kelompok belajar, guru, batas jumlah peserta, dan tanggal kedaluwarsa,
serta dinonaktifkan kapan saja. Catatan: siapa pun yang tahu kode bersama dan nama seorang peserta dapat masuk sebagai
peserta itu. Untuk kerahasiaan penuh, gunakan kode pribadi per peserta.

Pemasangan pada proyek yang sudah berjalan: jalankan `supabase/migrations/20261205000005_shared_codes.sql` di SQL Editor,
lalu `supabase functions deploy participant-login --no-verify-jwt`.

## 12. Paket Simulasi SKD 2–10

Selain Paket 1, tersedia 9 paket simulasi tambahan (Paket 2–10), masing-masing 110 soal baru sesuai kisi-kisi KepmenPANRB 674/2026:
30 TWK (Nasionalisme 6, Bela Negara 6, Integritas 6, Empat Konsensus 7, Bahasa Indonesia 5), 35 TIU (verbal 12, numerik 15, figural 8),
dan 45 TKP (Pelayanan Publik 8, Sosial Budaya 7, Jejaring Kerja 8, Adaptasi TIK 7, Antiradikalisme 7, Profesionalisme 8). Semua soal dilengkapi pembahasan.

- Sumber soal: `tools/paket_tambahan/soal/pNN.txt` (TWK, TIU induktif & silogisme, TKP), `analitis.py` (soal urutan/posisi, kunci diverifikasi brute force),
  `numerik.py` (kunci dihitung program), `figural.py` (gambar dibuat program; disimpan di `public/soal/pNN_*.png`).
- Bangun ulang: `python3 tools/paket_tambahan/build.py` → menghasilkan `supabase/tempel_di_sql_editor/4_paket_02.sql` … `4_paket_10.sql`
  dan `seed/questions_paket_02_10.json`. Posisi kunci jawaban diratakan A–E di setiap paket.
- Memasang ke Supabase: buka SQL Editor, tempel isi satu berkas `4_paket_NN.sql`, klik Run. Ulangi untuk setiap paket. Aman dijalankan ulang.

## 13. Target Formasi & Peta SKB (12 jabatan)

Peserta memilih **instansi**, **jabatan/formasi**, dan rincian formasi di menu **Target & Peta SKB**. Aplikasi lalu menampilkan:

- **Jenis tes SKB** sesuai KepmenPANRB 674/2026 Lampiran I huruf G: CAT BKN, 80 soal (materi dominan perhitungan) atau 100 soal, 90 menit (120 menit bagi disabilitas netra pada kebutuhan khusus disabilitas), benar 5 / salah 0, penambahan nilai TPK bagi peserta KDKMP/KNMP, dan instansi pembina penyusun materi.
- **Fokus materi** dengan porsi soal per materi. Setelah peserta mengerjakan simulasi SKB jabatan tersebut, urutan prioritas dihitung dari nilai per materinya.
- **Strategi belajar** dan tombol langsung ke **paket simulasi SKB** jabatan tersebut (1 paket penuh per jabatan, dengan pembahasan).

Jabatan: Pranata Komputer, Analis SDM Aparatur, Analis Pengelolaan Keuangan APBN (80), Perawat, Guru, Penyuluh Pertanian, Statistisi (80), Arsiparis, Auditor (80), Analis Kebijakan, Pengelola PBJ, Analis Hukum — seluruhnya jenjang Ahli Pertama, total 1.140 soal (4 pilihan A–D).

- Katalog & sebaran materi: `tools/skb/jabatan.json`; soal: `tools/skb/soal/KODE.txt`; soal hitungan berkunci program: `tools/skb/gen.py`.
- Bangun ulang: `python3 tools/skb/build.py` → `supabase/tempel_di_sql_editor/5_skb_0_struktur.sql` (tabel + katalog) dan `5_skb_KODE.sql` (paket per jabatan).
- Pasang: jalankan `5_skb_0_struktur.sql` sekali, lalu setiap `5_skb_KODE.sql`. Semua aman dijalankan ulang.
- Catatan: materi SKB resmi disusun instansi pembina masing-masing jabatan; kisi-kisi di aplikasi ini disusun dari standar kompetensi dan uraian tugas jabatan sebagai bahan latihan.
