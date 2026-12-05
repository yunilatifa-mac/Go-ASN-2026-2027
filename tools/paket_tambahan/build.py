"""Membangun Paket 2–10 Simulasi SKD CPNS 2026 (masing-masing 110 soal, kisi-kisi KepmenPANRB 674/2026).

Sumber:
  soal/pNN.txt   – TWK (30), TIU verbal induktif+silogisme (8), TKP (45) ditulis tangan
  analitis.py    – TIU verbal analitis (4), diverifikasi brute force
  numerik.py     – TIU numerik (15), kunci dihitung program
  figural.py     – TIU figural (8), gambar dibuat program
Keluaran:
  public/soal/pNN_*.png
  seed/questions_paket_02_10.json
  supabase/tempel_di_sql_editor/4_paket_NN.sql (satu berkas per paket)
"""
import difflib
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
import analitis  # noqa: E402
import figural  # noqa: E402
import numerik  # noqa: E402

LBL = "ABCDE"
PACKAGES = [int(a) for a in sys.argv[1:]] or list(range(2, 11))

TWK_PLAN = {"Nasionalisme": 6, "Bela Negara": 6, "Integritas": 6, "Empat Konsensus Kebangsaan": 7, "Bahasa Indonesia": 5}
TKP_PLAN = {"Pelayanan Publik": 8, "Sosial Budaya": 7, "Jejaring Kerja": 8,
            "Adaptasi Teknologi Informasi dan Komunikasi": 7, "Antiradikalisme": 7, "Profesionalisme": 8}
TIU_PLAN = {("Kemampuan Verbal", "Penalaran Induktif"): 4, ("Kemampuan Verbal", "Silogisme"): 4, ("Kemampuan Verbal", "Analitis"): 4,
            ("Kemampuan Numerik", "Berhitung"): 4, ("Kemampuan Numerik", "Soal Cerita"): 4, ("Kemampuan Numerik", "Deret Angka"): 4,
            ("Kemampuan Numerik", "Perbandingan Kuantitatif"): 3,
            ("Kemampuan Figural", "Analogi"): 3, ("Kemampuan Figural", "Penalaran Matriks"): 3, ("Kemampuan Figural", "Serial"): 2}


def parse(path):
    """Kembalikan dict subtest -> daftar soal mentah."""
    out = {"TWK": [], "TIU": [], "TKP": []}
    sub = materi = None
    cur = None
    for raw in path.read_text(encoding="utf-8").splitlines():
        ln = raw.rstrip()
        if not ln.strip():
            continue
        if ln.startswith("@"):
            sub = ln[1:].strip(); continue
        if ln.startswith("## "):
            parts = [p.strip() for p in ln[3:].split("|")]
            cur = {"subtest": sub, "materi": materi, "submateri": parts[0],
                   "difficulty": parts[1] if len(parts) > 1 else "sedang", "q": [], "opts": [], "ex": ""}
            out[sub].append(cur); continue
        if ln.startswith("#"):
            materi = ln[1:].strip(); continue
        if ln.startswith("Q: "):
            cur["q"].append(ln[3:]); continue
        if ln.startswith("E: "):
            cur["ex"] = ln[3:].strip(); continue
        m = re.match(r"^([+\-12345]) (.+)$", ln)
        if m and cur is not None and (cur["opts"] or cur["q"]) and (cur["opts"] or True):
            if m.group(1) in "+-" or (sub == "TKP"):
                cur["opts"].append((m.group(1), m.group(2).strip())); continue
        if cur is not None and not cur["opts"]:
            cur["q"].append(ln); continue
        raise ValueError(f"{path.name}: baris tidak dikenali: {ln!r}")
    return out


BAGS = {}


def key_pos(pkg, kind):
    """Posisi kunci diambil dari 'kantong' berimbang agar sebaran A–E merata dalam satu paket."""
    bag = BAGS.setdefault((pkg, kind), [])
    if not bag:
        items = list(range(5)) * 4
        random.Random(f"kantong-{pkg}-{kind}-{len(BAGS)}").shuffle(items)
        bag.extend(items)
    return bag.pop()


def place_key(items, pos, is_key):
    k = next(i for i, it in enumerate(items) if is_key(it))
    key = items.pop(k)
    items.insert(pos, key)
    return items


def finalize(pkg, raw):
    """Ubah soal mentah menjadi format akhir dengan opsi diacak (posisi kunci acak)."""
    rng = random.Random(f"opsi-{pkg}-{raw['subtest']}-{raw['q'][0][:40]}")
    text = "\n".join(raw["q"]).strip()
    if raw["subtest"] == "TKP":
        ws = [int(s) for s, _ in raw["opts"]]
        assert sorted(ws) == [1, 2, 3, 4, 5], (pkg, text[:60], ws)
        items = [(t, int(s)) for s, t in raw["opts"]]
        rng.shuffle(items)
        items = place_key(items, key_pos(pkg, "tkp"), lambda it: it[1] == 5)
        opts = [{"label": LBL[i], "text": t, "weight": w} for i, (t, w) in enumerate(items)]
        best = next(o["label"] for o in opts if o["weight"] == 5)
        ex = (f"Respons paling ideal adalah opsi {best} (skor 5). Urutan skor: "
              + ", ".join(f"{o['label']} = {o['weight']}" for o in opts)
              + f". Indikator yang diukur: {raw['submateri'].lower()} ({raw['materi']}).")
        if raw["ex"]:
            ex += " " + raw["ex"]
    else:
        signs = [s for s, _ in raw["opts"]]
        assert signs.count("+") == 1 and signs.count("-") == 4, (pkg, text[:60], signs)
        items = [(t, 5 if s == "+" else 0) for s, t in raw["opts"]]
        rng.shuffle(items)
        items = place_key(items, key_pos(pkg, "pg"), lambda it: it[1] == 5)
        opts = [{"label": LBL[i], "text": t, "weight": w} for i, (t, w) in enumerate(items)]
        assert raw["ex"], (pkg, text[:60])
        ex = raw["ex"]
    return {"subtest": raw["subtest"], "materi": raw["materi"], "submateri": raw["submateri"], "difficulty": raw["difficulty"],
            "question_text": text, "image_url": None, "options": opts, "explanation": ex}


def from_choice(pkg, materi, d, correct, wrong):
    rng = random.Random(f"opsi-{pkg}-{d['text'][:60]}")
    items = [(correct, 5)] + [(w, 0) for w in wrong]
    rng.shuffle(items)
    items = place_key(items, key_pos(pkg, "pg"), lambda it: it[1] == 5)
    return {"subtest": "TIU", "materi": materi, "submateri": d["sub"], "difficulty": d["diff"],
            "question_text": d["text"], "image_url": None,
            "options": [{"label": LBL[i], "text": t, "weight": w} for i, (t, w) in enumerate(items)], "explanation": d["ex"]}


def build_package(pkg):
    raw = parse(HERE / "soal" / f"p{pkg:02d}.txt")
    twk = [finalize(pkg, r) for r in raw["TWK"]]
    verbal = [finalize(pkg, r) for r in raw["TIU"]]
    tkp = [finalize(pkg, r) for r in raw["TKP"]]
    tiu = [q for q in verbal if q["submateri"] == "Penalaran Induktif"]
    tiu += [q for q in verbal if q["submateri"] == "Silogisme"]
    tiu += [from_choice(pkg, "Kemampuan Verbal", d, d["correct"], d["wrong"]) for d in analitis.generate(pkg)]
    for d in numerik.generate(pkg):
        if "fixed" in d:
            opts = [{"label": LBL[i], "text": t, "weight": 5 if t == d["key_text"] else 0} for i, t in enumerate(d["fixed"])]
            tiu.append({"subtest": "TIU", "materi": "Kemampuan Numerik", "submateri": d["sub"], "difficulty": d["diff"],
                        "question_text": d["text"], "image_url": None, "options": opts, "explanation": d["ex"]})
        else:
            tiu.append(from_choice(pkg, "Kemampuan Numerik", d, d["correct"], d["wrong"]))
    imgdir = ROOT / "public" / "soal"
    for d in figural.generate(pkg, str(imgdir)):
        tiu.append({"subtest": "TIU", "materi": "Kemampuan Figural", "submateri": d["sub"], "difficulty": d["diff"],
                    "question_text": d["text"], "image_url": d["image"],
                    "options": [{"label": l, "text": f"Gambar {l}", "weight": 5 if l == d["key"] else 0} for l in LBL],
                    "explanation": d["ex"]})
    # ---- validasi sebaran
    assert len(twk) == 30, (pkg, "TWK", len(twk))
    assert Counter(q["materi"] for q in twk) == Counter(TWK_PLAN), (pkg, Counter(q["materi"] for q in twk))
    assert len(tkp) == 45, (pkg, "TKP", len(tkp))
    assert Counter(q["materi"] for q in tkp) == Counter(TKP_PLAN), (pkg, Counter(q["materi"] for q in tkp))
    assert Counter((q["materi"], q["submateri"]) for q in tiu) == Counter(TIU_PLAN), (pkg, Counter((q["materi"], q["submateri"]) for q in tiu))
    qs = twk + tiu + tkp
    for i, q in enumerate(qs):
        st = q["subtest"]
        n = sum(1 for x in qs[:i] if x["subtest"] == st) + 1
        q["code"] = f"{st}-P{pkg:02d}-{n:02d}"
        ws = sorted(o["weight"] for o in q["options"])
        assert ws == ([1, 2, 3, 4, 5] if st == "TKP" else [0, 0, 0, 0, 5]), q["code"]
        assert len({o["text"] for o in q["options"]}) == 5, (q["code"], [o["text"] for o in q["options"]])
        assert q["difficulty"] in ("mudah", "sedang", "sulit"), q["code"]
    return qs


GENERATED = {"Analitis", "Berhitung", "Soal Cerita", "Deret Angka", "Perbandingan Kuantitatif"}


def similarity_report(all_qs):
    old = json.loads((ROOT / "seed" / "questions_skd_2026.json").read_text(encoding="utf-8"))
    pool = [(q["code"], q["question_text"]) for q in old]
    warn = 0
    for q in all_qs:
        if q["image_url"] or q["submateri"] in GENERATED:
            continue
        for code, t in pool:
            if difflib.SequenceMatcher(None, q["question_text"], t).quick_ratio() > .72 and \
                    difflib.SequenceMatcher(None, q["question_text"], t).ratio() > .72:
                print(f"  ! mirip: {q['code']} ~ {code}")
                warn += 1
        pool.append((q["code"], q["question_text"]))
    return warn


NS = uuid.UUID("6f1d2a40-0b6e-4a2c-9a52-2026a5d0c0de")


def sid(*parts):
    return str(uuid.uuid5(NS, "/".join(parts)))


def lit(v):
    if v is None:
        return "null"
    return "'" + str(v).replace("'", "''") + "'"


def sql_for(pkg, qs):
    bank = sid("bank", "skd-paket-2-10")
    pid = sid("package", f"skd-{pkg}")
    out = [f"-- GO ASN 2026 · Simulasi SKD CPNS 2026 – Paket {pkg} (110 soal: 30 TWK, 35 TIU, 45 TKP)",
           "-- Dibuat otomatis oleh tools/paket_tambahan/build.py. Aman dijalankan ulang.",
           "begin;",
           f"insert into public.question_banks (id, name, exam_kind, category_id, description) values ({lit(bank)}, "
           "'Bank Soal SKD 2026 – Paket 2 s.d. 10', 'SKD', (select id from public.exam_categories where code = 'SKD'), "
           "'Soal tambahan sesuai kisi-kisi KepmenPANRB 674/2026') on conflict (id) do nothing;"]
    for q in qs:
        qid = sid("question", q["code"])
        out.append("insert into public.questions (id, code, bank_id, subtest, materi, submateri, difficulty, question_text, image_url) values ("
                   + ", ".join([lit(qid), lit(q["code"]), lit(bank), lit(q["subtest"]), lit(q["materi"]), lit(q["submateri"]),
                                lit(q["difficulty"]), lit(q["question_text"]), lit(q["image_url"])]) + ") on conflict (id) do nothing;")
        for o in q["options"]:
            out.append(f"insert into public.answer_options (id, question_id, label, option_text, weight) values "
                       f"({lit(sid('option', q['code'], o['label']))}, {lit(qid)}, {lit(o['label'])}, {lit(o['text'])}, {o['weight']}) on conflict (id) do nothing;")
        out.append(f"insert into public.explanations (question_id, content) values ({lit(qid)}, {lit(q['explanation'])}) on conflict (question_id) do nothing;")
    out.append("insert into public.exam_packages (id, title, description, exam_kind, category_id, mode, need_type, duration_minutes, duration_netra_minutes) values ("
               f"{lit(pid)}, {lit(f'Simulasi SKD CPNS 2026 – Paket {pkg}')}, '110 soal sesuai KepmenPANRB 674/2026: 30 TWK, 35 TIU, 45 TKP.', 'SKD', "
               "(select id from public.exam_categories where code = 'SKD'), 'simulasi', 'umum', 100, 130) on conflict (id) do nothing;")
    for i, q in enumerate(qs):
        out.append(f"insert into public.package_questions (package_id, question_id, position) values ({lit(pid)}, {lit(sid('question', q['code']))}, {i + 1}) on conflict do nothing;")
    out.append(f"update public.exam_packages set is_published = true where id = {lit(pid)};")
    out.append("commit;")
    out.append(f"select 'Paket {pkg} siap: ' || count(*) || ' soal' as hasil from public.package_questions where package_id = {lit(pid)};")
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    all_qs = []
    for p in PACKAGES:
        qs = build_package(p)
        all_qs += qs
        dest = ROOT / "supabase" / "tempel_di_sql_editor" / f"4_paket_{p:02d}.sql"
        dest.write_text(sql_for(p, qs), encoding="utf-8")
        keys = Counter(next(o["label"] for o in q["options"] if o["weight"] == 5) for q in qs if q["subtest"] != "TKP")
        print(f"Paket {p}: {len(qs)} soal · sebaran kunci TWK+TIU {dict(sorted(keys.items()))} · {dest.name} {dest.stat().st_size // 1024} KB")
    w = similarity_report(all_qs)
    print("Peringatan kemiripan:", w)
    if PACKAGES == list(range(2, 11)):
        (ROOT / "seed" / "questions_paket_02_10.json").write_text(json.dumps(all_qs, ensure_ascii=False, indent=1), encoding="utf-8")
