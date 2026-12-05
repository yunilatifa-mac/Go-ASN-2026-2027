"""Membangun bank soal awal (110 soal SKD) sesuai kisi-kisi KepmenPANRB 674/2026.

Sumber: dokumen latihan 110 soal (soal_lama.md). Penyesuaian 2026:
  - TIU verbal "analogi" diganti "penalaran induktif" (soal 1–4)
  - TIU numerik 25–27 diganti format "perbandingan kuantitatif"
  - TIU figural "ketidaksamaan gambar" diganti "penalaran matriks" (soal 31–33)
  - TWK "Pilar Negara" menjadi "Empat Konsensus Kebangsaan"
Keluaran: seed/questions_skd_2026.json dan supabase/seed.sql
"""
import json, re, sys, uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
md = (ROOT / "tools" / "soal_lama.md").read_text(encoding="utf-8")


def section(start, end):
    s = md.index(start)
    e = md.index(end, s) if end else len(md)
    return md[s:e]


def clean(t):
    t = t.replace("\\\n", "\n").replace("\\", "")
    t = re.sub(r"\n{3,}", "\n\n", t)
    return t.strip()


def parse_questions(block):
    parts = re.split(r"\n\*\*(\d+)\.\*\*\s*", "\n" + block)
    out = {}
    for i in range(1, len(parts), 2):
        num = int(parts[i]); body = parts[i + 1]
        body = re.split(r"\n#{2,3} ", body)[0]
        lines = body.split("\n")
        stem, opts = [], []
        for ln in lines:
            m = re.match(r"^([A-E])\. (.*?)\\?$", ln.strip())
            if m and (opts or not any(l.startswith("A. ") for l in [])):
                opts.append((m.group(1), m.group(2).strip()))
            elif not opts:
                stem.append(ln)
        stem_t = clean("\n".join(stem))
        stem_t = re.sub(r"\n*\[?(Gambar soal \d+|image[^\n]*)\]?\s*$", "", stem_t, flags=re.I).strip()
        out[num] = {"stem": stem_t, "options": opts}
    return out


def parse_key_table(block):
    rows = {}
    for ln in block.splitlines():
        m = re.match(r"^\|\s*(\d+)\s*\|\s*([A-E])\s*\|\s*(.*?)\s*\|\s*$", ln)
        if m:
            rows[int(m.group(1))] = (m.group(2), m.group(3))
    return rows


def parse_tkp_table(block):
    rows = {}
    for ln in block.splitlines():
        m = re.match(r"^\|\s*(\d+)\s*\|" + r"\s*(\d)\s*\|" * 5 + r"\s*$", ln)
        if m:
            rows[int(m.group(1))] = [int(m.group(k)) for k in range(2, 7)]
    return rows


twk_q = parse_questions(section("## Bagian 1.", "## Bagian 2."))
tiu_q = parse_questions(section("## Bagian 2.", "## Bagian 3."))
tkp_q = parse_questions(section("## Bagian 3.", "## Kunci Jawaban"))
twk_k = parse_key_table(section("### Kunci TWK", "### Kunci TIU"))
tiu_k = parse_key_table(section("### Kunci TIU", "### Skor TKP"))
tkp_w = parse_tkp_table(section("### Skor TKP", None))
assert len(twk_q) == 30 and len(tiu_q) == 35 and len(tkp_q) == 45, (len(twk_q), len(tiu_q), len(tkp_q))
assert len(twk_k) == 30 and len(tiu_k) == 35 and len(tkp_w) == 45

LBL = "ABCDE"

# ---------------- TWK ----------------
TWK_META = {
    **{n: "Nasionalisme" for n in range(1, 7)},
    **{n: "Bela Negara" for n in range(7, 13)},
    **{n: "Integritas" for n in range(13, 19)},
    **{n: "Empat Konsensus Kebangsaan" for n in range(19, 26)},
    **{n: "Bahasa Indonesia" for n in range(26, 31)},
}
TWK_SUB = {
    1: "Kepentingan nasional", 2: "Cita-cita dan tujuan nasional", 3: "Identitas nasional",
    4: "Kepentingan nasional", 5: "Cinta tanah air", 6: "Kesadaran berbangsa dan bernegara",
    7: "Dasar hukum bela negara", 8: "Nilai dasar bela negara", 9: "Menjaga keutuhan wilayah",
    10: "Kemampuan awal bela negara", 11: "Ancaman terhadap kedaulatan", 12: "Bela negara di lingkungan kerja",
    13: "Kejujuran", 14: "Konsistensi", 15: "Keteguhan moral", 16: "Kejujuran",
    17: "Tanggung jawab", 18: "Komitmen terhadap kepentingan negara",
    19: "Pancasila", 20: "Pancasila", 21: "UUD NRI Tahun 1945", 22: "UUD NRI Tahun 1945",
    23: "NKRI", 24: "Bhinneka Tunggal Ika", 25: "NKRI",
    26: "Kedudukan bahasa Indonesia", 27: "Penggunaan bahasa Indonesia", 28: "Kalimat efektif",
    29: "Ejaan", 30: "Kata baku",
}
TWK_DIFF = {6: "mudah", 21: "mudah", 24: "mudah", 30: "mudah", 7: "sedang", 22: "sulit", 11: "sulit", 4: "sulit", 9: "sulit"}

questions = []


def add(subtest, materi, sub, diff, text, options, explanation, image=None):
    code = f"{subtest}-{sum(1 for q in questions if q['subtest'] == subtest) + 1:04d}"
    questions.append({
        "code": code, "subtest": subtest, "materi": materi, "submateri": sub, "difficulty": diff,
        "question_text": text, "image_url": image, "options": options, "explanation": explanation,
    })


def key_opts(opt_pairs, key):
    return [{"label": l, "text": t, "weight": 5 if l == key else 0} for l, t in opt_pairs]


for n in range(1, 31):
    q = twk_q[n]; k, ex = twk_k[n]
    assert [l for l, _ in q["options"]] == list(LBL), n
    add("TWK", TWK_META[n], TWK_SUB[n], TWK_DIFF.get(n, "sedang"), q["stem"], key_opts(q["options"], k), ex)

# ---------------- TIU ----------------
NEW_TIU = {
    1: dict(sub="Penalaran Induktif", diff="sedang", text=(
        "Data lima tahun terakhir di 40 kantor kecamatan menunjukkan bahwa setelah menerapkan antrean daring, "
        "rata-rata waktu tunggu warga turun 30–40%. Kantor Kecamatan Sukamaju yang karakteristiknya serupa akan "
        "menerapkan antrean daring bulan depan. Perkiraan yang paling mungkin benar adalah ………"),
        opts=["Waktu tunggu di Kecamatan Sukamaju pasti turun tepat 40%.",
              "Waktu tunggu di Kecamatan Sukamaju kemungkinan besar akan turun.",
              "Waktu tunggu di Kecamatan Sukamaju akan naik karena warga belum terbiasa.",
              "Antrean daring tidak berpengaruh terhadap waktu tunggu.",
              "Semua kantor kecamatan di Indonesia sudah menerapkan antrean daring."],
        key="B", ex="Pola konsisten pada 40 kantor serupa mendukung perkiraan bahwa waktu tunggu kemungkinan turun; kepastian angka tepat (A) tidak dapat disimpulkan secara induktif."),
    2: dict(sub="Penalaran Induktif", diff="sedang", text=(
        "Survei di 25 puskesmas menunjukkan bahwa puskesmas yang membuka layanan sore hari mencatat kunjungan pasien "
        "usia kerja dua kali lebih banyak daripada puskesmas yang hanya buka pagi, sedangkan kunjungan pasien lansia "
        "relatif sama. Generalisasi yang paling tepat adalah ………"),
        opts=["Layanan sore hari meningkatkan kunjungan pasien lansia.",
              "Pasien usia kerja tidak membutuhkan layanan kesehatan.",
              "Semua puskesmas wajib buka 24 jam.",
              "Layanan sore hari cenderung memperluas akses bagi pasien usia kerja.",
              "Puskesmas yang buka pagi memiliki kualitas layanan lebih rendah."],
        key="D", ex="Data hanya menunjukkan perbedaan pada pasien usia kerja, sehingga generalisasi yang didukung data adalah layanan sore memperluas akses kelompok tersebut."),
    3: dict(sub="Penalaran Induktif", diff="mudah", text=(
        "Selama lima tahun terakhir, penjualan payung dan jas hujan di sebuah toko selalu meningkat tajam setiap "
        "November–Februari dan menurun pada Juni–Agustus. Penjelasan yang paling mungkin atas pola tersebut adalah ………"),
        opts=["Pola penjualan mengikuti musim hujan dan musim kemarau.",
              "Toko selalu memberikan diskon besar setiap November.",
              "Harga payung lebih murah pada akhir tahun.",
              "Pembeli lebih banyak menerima gaji pada akhir tahun.",
              "Pemasok hanya mengirim barang pada November–Februari."],
        key="A", ex="Periode kenaikan bertepatan dengan musim hujan dan penurunan dengan musim kemarau; penjelasan lain tidak didukung informasi."),
    4: dict(sub="Penalaran Induktif", diff="sedang", text=(
        "Persentase warga sebuah kabupaten yang mengurus administrasi kependudukan secara daring: 2021 = 20%, "
        "2022 = 32%, 2023 = 45%, 2024 = 57%, 2025 = 70%. Jika tren tersebut berlanjut, perkiraan yang paling masuk "
        "akal untuk tahun 2026 adalah ………"),
        opts=["Sekitar 60%", "Tetap 70%", "Sekitar 82%", "Tepat 100%", "Sekitar 95%"],
        key="C", ex="Kenaikan rata-rata sekitar 12–13 poin per tahun, sehingga 70% + ±12 ≈ 82%."),
    25: dict(sub="Perbandingan Kuantitatif", diff="sedang", text=(
        "P = 3/8 dari 240\nQ = 45% dari 200\n\nHubungan yang tepat antara P dan Q adalah ………"),
        opts=["P = Q", "P > Q", "P < Q", "P = 2Q", "Hubungan P dan Q tidak dapat ditentukan"],
        key="A", ex="P = 3/8 × 240 = 90 dan Q = 0,45 × 200 = 90, sehingga P = Q."),
    26: dict(sub="Perbandingan Kuantitatif", diff="sulit", text=(
        "Diketahui x² = 49 dan y = 7.\n\nHubungan yang tepat antara x dan y adalah ………"),
        opts=["x > y", "x < y", "x = y", "x = −y", "Hubungan x dan y tidak dapat ditentukan"],
        key="E", ex="x² = 49 berarti x = 7 atau x = −7. Jika x = 7 maka x = y, jika x = −7 maka x < y. Karena tidak pasti, hubungannya tidak dapat ditentukan."),
    27: dict(sub="Perbandingan Kuantitatif", diff="sedang", text=(
        "Tiga toko menjual beras dengan kualitas sama:\n- Toko A: Rp36.000 untuk 3 kg\n- Toko B: Rp50.000 untuk 4 kg\n"
        "- Toko C: Rp58.500 untuk 5 kg\n\nKesimpulan yang tepat adalah ………"),
        opts=["Toko A paling murah per kilogram.", "Toko B paling murah per kilogram.",
              "Toko C paling murah dan Toko B paling mahal per kilogram.",
              "Harga per kilogram ketiga toko sama.", "Toko A paling mahal per kilogram."],
        key="C", ex="Harga per kg: A = Rp12.000, B = Rp12.500, C = Rp11.700. Jadi C paling murah dan B paling mahal."),
}

FIG = {
    28: ("Analogi", "q28.png", "C", "sedang", "Gambar 1 berhubungan dengan gambar 2. Dengan pola yang sama, gambar 3 berhubungan dengan gambar ………"),
    29: ("Analogi", "q29.png", "A", "sedang", "Gambar 1 berhubungan dengan gambar 2. Dengan pola yang sama, gambar 3 berhubungan dengan gambar ………"),
    30: ("Analogi", "q30.png", "D", "mudah", "Gambar 1 berhubungan dengan gambar 2. Dengan pola yang sama, gambar 3 berhubungan dengan gambar ………"),
    31: ("Penalaran Matriks", "q31m.png", "B", "mudah", "Perhatikan matriks gambar berikut. Gambar yang tepat untuk mengisi kotak bertanda \"?\" adalah ………"),
    32: ("Penalaran Matriks", "q32m.png", "D", "sedang", "Perhatikan matriks gambar berikut. Gambar yang tepat untuk mengisi kotak bertanda \"?\" adalah ………"),
    33: ("Penalaran Matriks", "q33m.png", "E", "sulit", "Perhatikan matriks gambar berikut. Gambar yang tepat untuk mengisi kotak bertanda \"?\" adalah ………"),
    34: ("Serial", "q34.png", "A", "sedang", "Lanjutan dari pola gambar berikut adalah ………"),
    35: ("Serial", "q35.png", "C", "sedang", "Lanjutan dari pola gambar berikut adalah ………"),
}
FIG_EX = {
    31: "Setiap baris berisi bangun yang sama dengan jumlah bertambah 1, 2, 3. Baris ketiga berisi segitiga, sehingga kotak kosong berisi tiga segitiga.",
    32: "Setiap baris memuat lingkaran, persegi, dan segitiga satu kali; warna ditentukan baris (putih, hitam, abu-abu). Baris ketiga belum memiliki persegi, jadi jawabannya persegi abu-abu.",
    33: "Kolom ketiga merupakan gabungan (tumpukan) gambar kolom pertama dan kedua. Lingkaran digabung garis tegak menghasilkan lingkaran dengan garis tegak.",
}

TIU_SUB = {**{n: ("Kemampuan Verbal", "Penalaran Induktif") for n in range(1, 5)},
           **{n: ("Kemampuan Verbal", "Silogisme") for n in range(5, 9)},
           **{n: ("Kemampuan Verbal", "Analitis") for n in range(9, 13)},
           **{n: ("Kemampuan Numerik", "Berhitung") for n in range(13, 17)},
           **{n: ("Kemampuan Numerik", "Soal Cerita") for n in range(17, 21)},
           **{n: ("Kemampuan Numerik", "Deret Angka") for n in range(21, 25)},
           **{n: ("Kemampuan Numerik", "Perbandingan Kuantitatif") for n in range(25, 28)}}
TIU_DIFF = {5: "mudah", 6: "mudah", 7: "sedang", 8: "sedang", 9: "sedang", 10: "mudah", 11: "sulit", 12: "sulit",
            13: "mudah", 14: "sedang", 15: "sedang", 16: "mudah", 17: "sulit", 18: "sulit", 19: "mudah", 20: "sedang",
            21: "mudah", 22: "sedang", 23: "sedang", 24: "sulit"}

for n in range(1, 36):
    if n in NEW_TIU:
        d = NEW_TIU[n]
        materi = TIU_SUB[n][0]
        add("TIU", materi, d["sub"], d["diff"], d["text"],
            [{"label": LBL[i], "text": t, "weight": 5 if LBL[i] == d["key"] else 0} for i, t in enumerate(d["opts"])],
            d["ex"])
    elif n in FIG:
        sub, img, key, diff, text = FIG[n]
        ex = FIG_EX.get(n) or tiu_k[n][1]
        if n not in FIG_EX:
            assert tiu_k[n][0] == key, (n, tiu_k[n])
        add("TIU", "Kemampuan Figural", sub, diff, text,
            [{"label": l, "text": f"Gambar {l}", "weight": 5 if l == key else 0} for l in LBL], ex,
            image=f"/soal/{img}")
    else:
        q = tiu_q[n]; k, ex = tiu_k[n]
        assert [l for l, _ in q["options"]] == list(LBL), (n, q["options"])
        add("TIU", TIU_SUB[n][0], TIU_SUB[n][1], TIU_DIFF.get(n, "sedang"), q["stem"], key_opts(q["options"], k), ex)

# ---------------- TKP ----------------
TKP_META = {**{n: "Pelayanan Publik" for n in range(1, 9)},
            **{n: "Sosial Budaya" for n in range(9, 16)},
            **{n: "Jejaring Kerja" for n in range(16, 24)},
            **{n: "Adaptasi Teknologi Informasi dan Komunikasi" for n in range(24, 31)},
            **{n: "Antiradikalisme" for n in range(31, 38)},
            **{n: "Profesionalisme" for n in range(38, 46)}}
TKP_SUB = {
    1: "Orientasi pelayanan", 2: "Respons cepat dan ramah", 3: "Pelayanan tanpa pamrih", 4: "Perbaikan kualitas layanan",
    5: "Pelayanan inklusif", 6: "Pelayanan tanpa pamrih", 7: "Efektivitas pelayanan", 8: "Perbaikan kualitas layanan",
    9: "Adaptasi sosial", 10: "Toleransi", 11: "Menghargai keberagaman", 12: "Hubungan sosial positif",
    13: "Adaptasi sosial", 14: "Komunitas harmonis", 15: "Menghargai keberagaman",
    16: "Kolaborasi eksternal", 17: "Kerja sama tim", 18: "Memelihara hubungan kerja", 19: "Kerja sama tim",
    20: "Komunikasi efektif", 21: "Kolaborasi internal", 22: "Memelihara hubungan kerja", 23: "Mendorong peran aktif berbagai pihak",
    24: "Penerimaan perubahan teknologi", 25: "Etika dan keamanan TIK", 26: "Peningkatan efektivitas tugas",
    27: "Etika dan keamanan TIK", 28: "Peningkatan efektivitas tugas", 29: "Pemanfaatan TIK secara bijak",
    30: "Peningkatan efektivitas tugas",
    31: "Menerima perbedaan ideologi sesuai Pancasila", 32: "Menolak kekerasan", 33: "Menolak kekerasan",
    34: "Berpikir dan bertindak bijak", 35: "Menolak kekerasan", 36: "Menolak pemaksaan kehendak",
    37: "Menolak pemaksaan kehendak",
    38: "Keahlian sesuai bidang", 39: "Akuntabilitas", 40: "Komitmen kerja", 41: "Integritas",
    42: "Pengembangan kompetensi", 43: "Integritas", 44: "Kontribusi terhadap organisasi", 45: "Akuntabilitas",
}

for n in range(1, 46):
    q = tkp_q[n]; w = tkp_w[n]
    assert [l for l, _ in q["options"]] == list(LBL), n
    assert sorted(w) == [1, 2, 3, 4, 5], (n, w)
    best = LBL[w.index(5)]
    ex = (f"Respons paling ideal adalah opsi {best} (skor 5). Urutan skor: "
          + ", ".join(f"{LBL[i]} = {w[i]}" for i in range(5))
          + f". Indikator yang diukur: {TKP_SUB[n].lower()} ({TKP_META[n]}).")
    add("TKP", TKP_META[n], TKP_SUB[n], "sedang", q["stem"],
        [{"label": l, "text": t, "weight": w[i]} for i, (l, t) in enumerate(q["options"])], ex)

# ---------------- Validasi ----------------
from collections import Counter
cnt = Counter(q["subtest"] for q in questions)
assert cnt == {"TWK": 30, "TIU": 35, "TKP": 45}, cnt
for q in questions:
    assert len(q["options"]) == 5 and q["question_text"] and q["explanation"], q["code"]
    ws = [o["weight"] for o in q["options"]]
    if q["subtest"] == "TKP":
        assert sorted(ws) == [1, 2, 3, 4, 5], q["code"]
    else:
        assert sorted(ws) == [0, 0, 0, 0, 5], q["code"]
    assert "[Gambar" not in q["question_text"], q["code"]
print("Sebaran:", dict(cnt))
print("Submateri TIU:", Counter((q["materi"], q["submateri"]) for q in questions if q["subtest"] == "TIU"))

(ROOT / "seed").mkdir(exist_ok=True)
(ROOT / "seed" / "questions_skd_2026.json").write_text(json.dumps(questions, ensure_ascii=False, indent=1), encoding="utf-8")

# ---------------- seed.sql ----------------
NS = uuid.UUID("6f1d2a40-0b6e-4a2c-9a52-2026a5d0c0de")


def sid(*parts):
    return str(uuid.uuid5(NS, "/".join(parts)))


def lit(v):
    if v is None:
        return "null"
    return "'" + str(v).replace("'", "''") + "'"


bank = sid("bank", "skd-awal")
pkg = sid("package", "skd-1")
sql = ["-- Bank soal awal GO ASN 2026 (110 soal SKD, kisi-kisi KepmenPANRB 674/2026)",
       "-- Dibuat otomatis oleh tools/build_seed.py. Aman dijalankan ulang (on conflict do nothing).",
       "begin;",
       f"insert into public.question_banks (id, name, exam_kind, category_id, description) values ({lit(bank)}, "
       "'Bank Soal SKD 2026 – Paket Awal', 'SKD', (select id from public.exam_categories where code = 'SKD'), "
       "'110 soal awal sesuai kisi-kisi KepmenPANRB 674/2026') on conflict (id) do nothing;"]
for i, q in enumerate(questions):
    qid = sid("question", q["code"])
    sql.append(
        "insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ("
        + ", ".join([lit(qid), lit(q["code"]), lit(bank), lit(q["subtest"]), lit(q["materi"]), lit(q["submateri"]),
                     lit(q["difficulty"]), lit(q["question_text"]), lit(q["image_url"])])
        + ") on conflict (id) do nothing;")
    vals = ", ".join(f"({lit(sid('option', q['code'], o['label']))}, {lit(qid)}, {lit(o['label'])}, {lit(o['text'])}, {o['weight']})"
                     for o in q["options"])
    sql.append(f"insert into public.answer_options (id, question_id, label, option_text, weight) values {vals} on conflict (id) do nothing;")
    sql.append(f"insert into public.explanations (question_id, content) values ({lit(qid)}, {lit(q['explanation'])}) on conflict (question_id) do nothing;")

sql.append(
    f"insert into public.exam_packages (id, title, description, exam_kind, category_id, mode, need_type, duration_minutes, duration_netra_minutes) values ("
    f"{lit(pkg)}, 'Simulasi SKD CPNS 2026 – Paket 1', '110 soal sesuai KepmenPANRB 674/2026: 30 TWK, 35 TIU, 45 TKP.', 'SKD', "
    "(select id from public.exam_categories where code = 'SKD'), 'simulasi', 'umum', 100, 130) on conflict (id) do nothing;")
for i, q in enumerate(questions):
    sql.append(f"insert into public.package_questions (package_id, question_id, position) values ({lit(pkg)}, {lit(sid('question', q['code']))}, {i + 1}) on conflict do nothing;")

for st, title in (("TWK", "Latihan TWK – 30 Soal"), ("TIU", "Latihan TIU – 35 Soal"), ("TKP", "Latihan TKP – 45 Soal")):
    lp = sid("package", "latihan", st)
    sql.append(
        f"insert into public.exam_packages (id, title, description, exam_kind, category_id, mode, need_type, duration_minutes, duration_netra_minutes) values ("
        f"{lit(lp)}, {lit(title)}, {lit('Latihan per materi ' + st + ' dengan pembahasan.')}, 'SKD', "
        f"(select id from public.exam_categories where code = 'SKD'), 'latihan', 'umum', "
        f"{ {'TWK': 30, 'TIU': 40, 'TKP': 40}[st] }, null) on conflict (id) do nothing;")
    for i, q in enumerate([q for q in questions if q["subtest"] == st]):
        sql.append(f"insert into public.package_questions (package_id, question_id, position) values ({lit(lp)}, {lit(sid('question', q['code']))}, {i + 1}) on conflict do nothing;")

sql.append("update public.exam_packages set is_published = true where id in ("
           + ", ".join(lit(x) for x in [pkg] + [sid("package", "latihan", s) for s in ("TWK", "TIU", "TKP")]) + ");")
sql.append("commit;")
(ROOT / "supabase" / "seed.sql").write_text("\n".join(sql) + "\n", encoding="utf-8")
print("seed.sql ditulis:", len(sql), "baris")
