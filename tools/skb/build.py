"""Membangun paket Simulasi SKB per jabatan (KepmenPANRB 674/2026 Lampiran I huruf G).

Sumber:
  jabatan.json        – katalog jabatan, instansi pembina, jumlah soal (80/100), sebaran materi
  soal/KODE.txt       – soal tulisan tangan (4 pilihan A–D, satu kunci, pembahasan)
  gen.py              – soal hitungan yang kuncinya dihitung program (opsional per jabatan)
Keluaran:
  supabase/tempel_di_sql_editor/5_skb_0_struktur.sql  (tabel + katalog jabatan)
  supabase/tempel_di_sql_editor/5_skb_KODE.sql        (bank soal + paket per jabatan)
  seed/questions_skb_2026.json
"""
import json
import random
import re
import sys
import uuid
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(HERE))
import gen  # noqa: E402

LBL = "ABCD"
NS = uuid.UUID("6f1d2a40-0b6e-4a2c-9a52-2026a5d0c0de")
JABATAN = json.loads((HERE / "jabatan.json").read_text(encoding="utf-8"))


def sid(*parts):
    return str(uuid.uuid5(NS, "/".join(parts)))


def lit(v):
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(v)
    return "'" + str(v).replace("'", "''") + "'"


def arr(items):
    return "array[" + ", ".join(lit(x) for x in items) + "]::text[]" if items else "'{}'::text[]"


def parse(path):
    out, materi, cur = [], None, None
    for raw in path.read_text(encoding="utf-8").splitlines():
        ln = raw.rstrip()
        if not ln.strip():
            continue
        if ln.startswith("## "):
            parts = [p.strip() for p in ln[3:].split("|")]
            cur = {"materi": materi, "sub": parts[0], "diff": parts[1] if len(parts) > 1 else "sedang", "q": [], "opts": [], "ex": ""}
            out.append(cur)
            continue
        if ln.startswith("#"):
            materi = ln[1:].strip()
            continue
        if ln.startswith("Q: "):
            cur["q"].append(ln[3:]); continue
        if ln.startswith("E: "):
            cur["ex"] = ln[3:].strip(); continue
        m = re.match(r"^([+\-]) (.+)$", ln)
        if m and cur is not None:
            cur["opts"].append((m.group(1), m.group(2).strip())); continue
        if cur is not None and not cur["opts"]:
            cur["q"].append(ln); continue
        raise ValueError(f"{path.name}: baris tidak dikenali: {ln!r}")
    res = []
    for c in out:
        signs = [s for s, _ in c["opts"]]
        assert signs.count("+") == 1 and len(signs) == 4, (path.name, c["q"][0][:70], signs)
        assert c["ex"], (path.name, c["q"][0][:70])
        res.append({"materi": c["materi"], "sub": c["sub"], "diff": c["diff"], "text": "\n".join(c["q"]).strip(),
                    "correct": next(t for s, t in c["opts"] if s == "+"), "wrong": [t for s, t in c["opts"] if s == "-"], "ex": c["ex"]})
    return res


def build(j):
    kode = j["kode"]
    path = HERE / "soal" / f"{kode}.txt"
    items = parse(path) if path.exists() else []
    items += gen.generate(kode)
    plan = {m["nama"]: m["porsi"] for m in j["materi"]}
    got = Counter(i["materi"] for i in items)
    assert got == Counter(plan), (kode, "sebaran tidak sesuai", dict(got), plan)
    assert len(items) == j["jumlah_soal"], (kode, len(items))
    # urutkan sesuai materi di kisi-kisi
    order = {m["nama"]: k for k, m in enumerate(j["materi"])}
    items.sort(key=lambda i: order[i["materi"]])
    bag = []
    qs = []
    for n, it in enumerate(items, 1):
        if not bag:
            bag = list(range(4)) * 5
            random.Random(f"skb-{kode}-{n}").shuffle(bag)
        wrong = list(dict.fromkeys(it["wrong"]))
        assert len(wrong) == 3 and it["correct"] not in wrong, (kode, it["text"][:60], wrong)
        rng = random.Random(f"skb-opsi-{kode}-{n}")
        rng.shuffle(wrong)
        pos = bag.pop()
        opts = wrong[:pos] + [it["correct"]] + wrong[pos:]
        assert it["diff"] in ("mudah", "sedang", "sulit"), (kode, it["diff"])
        qs.append({"code": f"SKB-{kode}-{n:03d}", "subtest": "SKB", "materi": it["materi"], "submateri": it["sub"],
                   "difficulty": it["diff"], "question_text": it["text"], "image_url": None,
                   "options": [{"label": LBL[k], "text": t, "weight": 5 if t == it["correct"] else 0} for k, t in enumerate(opts)],
                   "explanation": it["ex"]})
    texts = [q["question_text"] for q in qs]
    dup = [t for t, c in Counter(texts).items() if c > 1]
    assert not dup, (kode, "soal ganda", dup[:2])
    return qs


def jabatan_sql(j, urutan):
    return ("insert into public.skb_jabatan (kode, nama, kategori_code, pembina, jumlah_soal, dominan_hitung, ringkasan, instansi_umum, materi, tips, urutan) values ("
            + ", ".join([lit(j["kode"]), lit(j["nama"]), lit(j["kategori"]), lit(j["pembina"]), lit(j["jumlah_soal"]), lit(j["dominan_hitung"]),
                         lit(j["ringkasan"]), arr(j["instansi_umum"]),
                         lit(json.dumps([{"nama": m["nama"], "porsi": m["porsi"], "topik": m["topik"]} for m in j["materi"]], ensure_ascii=False)) + "::jsonb",
                         arr(j["tips"]), lit(urutan)])
            + ") on conflict (kode) do update set nama = excluded.nama, kategori_code = excluded.kategori_code, pembina = excluded.pembina, "
              "jumlah_soal = excluded.jumlah_soal, dominan_hitung = excluded.dominan_hitung, ringkasan = excluded.ringkasan, "
              "instansi_umum = excluded.instansi_umum, materi = excluded.materi, tips = excluded.tips, urutan = excluded.urutan;")


def package_sql(j, qs):
    kode = j["kode"]
    bank, pid = sid("bank", f"skb-{kode}"), sid("package", f"skb-{kode}")
    n = j["jumlah_soal"]
    out = [f"-- GO ASN 2026 · Simulasi SKB {j['nama']} ({n} soal, 90 menit) – KepmenPANRB 674/2026",
           "-- Dibuat otomatis oleh tools/skb/build.py. Jalankan setelah 5_skb_0_struktur.sql. Aman dijalankan ulang.",
           "begin;",
           f"insert into public.question_banks (id, name, exam_kind, category_id, description) values ({lit(bank)}, {lit('Bank Soal SKB – ' + j['nama'])}, 'SKB', "
           f"(select id from public.exam_categories where code = {lit(j['kategori'])}), {lit('Materi berdasarkan standar kompetensi jabatan; instansi pembina: ' + j['pembina'])}) on conflict (id) do nothing;"]
    for q in qs:
        qid = sid("question", q["code"])
        out.append("insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ("
                   + ", ".join([lit(qid), lit(q["code"]), lit(bank), "'SKB'", lit(q["materi"]), lit(q["submateri"]), lit(q["difficulty"]),
                                lit(q["question_text"]), "null"]) + ") on conflict (id) do nothing;")
        out.append("insert into public.answer_options (id, question_id, label, option_text, weight) values "
                   + ", ".join(f"({lit(sid('option', q['code'], o['label']))}, {lit(qid)}, {lit(o['label'])}, {lit(o['text'])}, {o['weight']})" for o in q["options"])
                   + " on conflict (id) do nothing;")
        out.append(f"insert into public.explanations (question_id, content) values ({lit(qid)}, {lit(q['explanation'])}) on conflict (question_id) do nothing;")
    desc = f"{n} soal kompetensi bidang {j['nama']}, 90 menit, benar 5 (maks. {n * 5}). Materi: " + ", ".join(m["nama"] for m in j["materi"]) + "."
    out.append("insert into public.exam_packages (id, title, description, exam_kind, category_id, mode, need_type, duration_minutes, duration_netra_minutes, skb_question_count, jabatan_kode) values ("
               + ", ".join([lit(pid), lit("Simulasi SKB – " + j["nama"]), lit(desc), "'SKB'", f"(select id from public.exam_categories where code = {lit(j['kategori'])})",
                            "'simulasi'", "'umum'", "90", "120", str(n), lit(kode)]) + ") on conflict (id) do nothing;")
    for i, q in enumerate(qs, 1):
        out.append(f"insert into public.package_questions (package_id, question_id, position) values ({lit(pid)}, {lit(sid('question', q['code']))}, {i}) on conflict do nothing;")
    out.append(f"update public.exam_packages set is_published = true where id = {lit(pid)};")
    out.append("commit;")
    out.append(f"select {lit('SKB ' + kode + ' siap: ')} || count(*) || ' soal' as hasil from public.package_questions where package_id = {lit(pid)};")
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    only = sys.argv[1:]
    dest = ROOT / "supabase" / "tempel_di_sql_editor"
    mig = (ROOT / "supabase" / "migrations" / "20261206000007_skb_target.sql").read_text(encoding="utf-8")
    struktur = mig + "\n-- ---------- Katalog jabatan SKB ----------\n" + "\n".join(jabatan_sql(j, k + 1) for k, j in enumerate(JABATAN)) + \
        "\nselect count(*) || ' jabatan SKB tersedia' as hasil from public.skb_jabatan;\n"
    (dest / "5_skb_0_struktur.sql").write_text(struktur, encoding="utf-8")
    all_qs = []
    for j in JABATAN:
        if only and j["kode"] not in only:
            continue
        if not (HERE / "soal" / f"{j['kode']}.txt").exists() and not gen.has(j["kode"]):
            print(f"- {j['kode']}: belum ada soal, dilewati")
            continue
        qs = build(j)
        all_qs += qs
        f = dest / f"5_skb_{j['kode']}.sql"
        f.write_text(package_sql(j, qs), encoding="utf-8")
        keys = Counter(next(o["label"] for o in q["options"] if o["weight"] == 5) for q in qs)
        print(f"{j['kode']}: {len(qs)} soal · kunci {dict(sorted(keys.items()))} · {f.name} {f.stat().st_size // 1024} KB")
    if not only:
        (ROOT / "seed" / "questions_skb_2026.json").write_text(json.dumps(all_qs, ensure_ascii=False, indent=1), encoding="utf-8")
