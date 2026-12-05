"""Generator soal TIU verbal analitis (urutan/posisi) dengan verifikasi brute force:
setiap soal dijamin memiliki tepat satu susunan yang memenuhi semua syarat."""
import itertools
import random

NAMES = [["Andi", "Bayu", "Citra", "Dewi", "Eko"], ["Fajar", "Gita", "Hana", "Irfan", "Joko"],
         ["Kirana", "Lukman", "Maya", "Nanda", "Oki"], ["Putri", "Raka", "Sari", "Tono", "Umi"],
         ["Vina", "Wawan", "Yudi", "Zahra", "Arif"], ["Bima", "Cahya", "Dimas", "Elsa", "Fikri"],
         ["Galih", "Hesti", "Indra", "Jihan", "Kevin"], ["Laras", "Mira", "Nugi", "Omar", "Prita"],
         ["Rani", "Satria", "Tiara", "Ujang", "Wulan"], ["Yoga", "Zaki", "Ayu", "Beni", "Cici"]]

CONTEXTS = [
    dict(intro="Lima pegawai, yaitu {names}, tiba di kantor pada pagi hari secara bergantian (tidak ada yang tiba bersamaan). Diketahui:",
         ord="tiba ke-{k}", before="tiba lebih awal daripada", after_imm="tiba tepat setelah", first="pertama tiba", last="terakhir tiba"),
    dict(intro="Lima peserta seleksi, yaitu {names}, mendapat giliran wawancara berurutan dari giliran 1 sampai 5. Diketahui:",
         ord="mendapat giliran ke-{k}", before="diwawancarai lebih dulu daripada", after_imm="diwawancarai tepat setelah", first="diwawancarai pertama", last="diwawancarai terakhir"),
    dict(intro="Lima pegawai, yaitu {names}, dijadwalkan piket dari Senin sampai Jumat, masing-masing satu hari. Diketahui:",
         ord="piket pada hari {day}", before="piket lebih awal daripada", after_imm="piket sehari setelah", first="piket pada hari Senin", last="piket pada hari Jumat"),
    dict(intro="Lima pemateri, yaitu {names}, akan presentasi secara berurutan dalam satu sesi rapat. Diketahui:",
         ord="presentasi ke-{k}", before="presentasi lebih dulu daripada", after_imm="presentasi tepat setelah", first="presentasi pertama", last="presentasi terakhir"),
    dict(intro="Lima orang, yaitu {names}, duduk berjajar pada kursi nomor 1 sampai 5 dari kiri ke kanan. Diketahui:",
         ord="duduk di kursi nomor {k}", before="duduk lebih ke kiri daripada", after_imm="duduk tepat di sebelah kanan", first="duduk di kursi paling kiri", last="duduk di kursi paling kanan"),
]
DAYS = ["Senin", "Selasa", "Rabu", "Kamis", "Jumat"]


def ordtxt(ctx, k):
    return ctx["ord"].format(k=k + 1, day=DAYS[k])


def constraint_pool(n):
    pool = []
    for a, b in itertools.permutations(range(n), 2):
        pool.append(("before", a, b))
        pool.append(("imm", a, b))      # a tepat setelah b
        pool.append(("adj_not", min(a, b), max(a, b)))
    for a in range(n):
        for k in range(n):
            pool.append(("at", a, k))
            pool.append(("not_at", a, k))
    return list(dict.fromkeys(pool))


def holds(c, pos):
    t = c[0]
    if t == "before":
        return pos[c[1]] < pos[c[2]]
    if t == "imm":
        return pos[c[1]] == pos[c[2]] + 1
    if t == "adj_not":
        return abs(pos[c[1]] - pos[c[2]]) != 1
    if t == "at":
        return pos[c[1]] == c[2]
    if t == "not_at":
        return pos[c[1]] != c[2]


def describe(c, ctx, names):
    t = c[0]
    if t == "before":
        return f"{names[c[1]]} {ctx['before']} {names[c[2]]}."
    if t == "imm":
        return f"{names[c[1]]} {ctx['after_imm']} {names[c[2]]}."
    if t == "adj_not":
        if "kursi" in ctx["ord"]:
            return f"{names[c[1]]} dan {names[c[2]]} tidak duduk bersebelahan."
        return f"Urutan {names[c[1]]} dan {names[c[2]]} tidak berurutan langsung (tidak bersebelahan)."
    if t == "at":
        if c[2] == 0:
            return f"{names[c[1]]} {ctx['first']}."
        if c[2] == 4:
            return f"{names[c[1]]} {ctx['last']}."
        return f"{names[c[1]]} {ordtxt(ctx, c[2])}."
    if t == "not_at":
        if c[2] == 0:
            return f"{names[c[1]]} tidak {ctx['first']}."
        if c[2] == 4:
            return f"{names[c[1]]} tidak {ctx['last']}."
        return f"{names[c[1]]} tidak {ordtxt(ctx, c[2])}."


def solutions(cons, n=5):
    out = []
    for perm in itertools.permutations(range(n)):  # perm[i] = posisi orang i
        if all(holds(c, perm) for c in cons):
            out.append(perm)
    return out


def make_puzzle(rng, names, ctx):
    n = 5
    target = list(range(n)); rng.shuffle(target)  # target[i] = posisi orang i
    pool = [c for c in constraint_pool(n) if holds(c, target)]
    weights = {"before": 3, "imm": 2, "adj_not": 1, "at": 1, "not_at": 2}
    while True:
        rng.shuffle(pool)
        cons = []
        for c in sorted(pool, key=lambda c: -weights[c[0]] * rng.random()):
            if sum(1 for x in cons if x[0] == "at") >= 1 and c[0] == "at":
                continue
            cons.append(c)
            sols = solutions(cons)
            if len(sols) == 1:
                break
        # buang syarat yang tidak perlu
        for c in list(cons):
            trial = [x for x in cons if x != c]
            if len(solutions(trial)) == 1:
                cons = trial
        if 3 <= len(cons) <= 6 and len({c[0] for c in cons}) >= 2:
            return cons, solutions(cons)[0]


def question(rng, idx, names, ctx_i):
    ctx = CONTEXTS[ctx_i]
    cons, sol = make_puzzle(rng, names, ctx)
    who_at = {sol[i]: i for i in range(5)}
    lines = "\n".join(f"{j + 1}. {describe(c, ctx, names)}" for j, c in enumerate(cons))
    intro = ctx["intro"].format(names=", ".join(names[:4]) + ", dan " + names[4])
    qtype = idx % 3
    order_names = [names[who_at[k]] for k in range(5)]
    if qtype == 0:
        k = rng.randrange(5)
        if "kursi" in ctx["ord"]:
            ask = f"Orang yang duduk di kursi nomor {k + 1} adalah ………"
        elif "hari" in ctx["ord"]:
            ask = f"Pegawai yang piket pada hari {DAYS[k]} adalah ………"
        else:
            ask = f"Orang yang {ordtxt(ctx, k)} adalah ………"
        key = names[who_at[k]]
        wrong = [x for x in names if x != key]
        rng.shuffle(wrong)
    elif qtype == 1:
        ask = "Urutan yang tepat dari pertama sampai terakhir adalah ………" if "kursi" not in ctx["ord"] else "Susunan duduk dari kursi nomor 1 sampai 5 adalah ………"
        if "hari" in ctx["ord"]:
            ask = "Urutan piket dari Senin sampai Jumat adalah ………"
        key = ", ".join(order_names)
        wrong = set()
        while len(wrong) < 4:
            p = order_names[:]
            i, j = rng.sample(range(5), 2)
            p[i], p[j] = p[j], p[i]
            if rng.random() < .4:
                i, j = rng.sample(range(5), 2); p[i], p[j] = p[j], p[i]
            if p != order_names:
                wrong.add(", ".join(p))
        wrong = list(wrong)
    else:
        a, b = rng.sample(range(5), 2)
        k = rng.randrange(5)
        truths = [f"{names[a]} {ctx['before']} {names[b]}" if sol[a] < sol[b] else f"{names[b]} {ctx['before']} {names[a]}",
                  f"{names[who_at[k]]} {ordtxt(ctx, k)}"]
        premis = {describe(c, ctx, names).rstrip(".") for c in cons}
        truths = [t for t in truths if t not in premis]
        if not truths:
            truths = [f"{names[who_at[k]]} {ordtxt(ctx, k)}" for k in range(5) if f"{names[who_at[k]]} {ordtxt(ctx, k)}" not in premis]
        key = truths[rng.randrange(len(truths))]
        fals = []
        for _ in range(40):
            x, y = rng.sample(range(5), 2)
            s = f"{names[x]} {ctx['before']} {names[y]}"
            if sol[x] > sol[y] and s not in fals:
                fals.append(s)
            z, m = rng.randrange(5), rng.randrange(5)
            s2 = f"{names[z]} {ordtxt(ctx, m)}"
            if sol[z] != m and s2 not in fals:
                fals.append(s2)
        rng.shuffle(fals)
        wrong = fals[:4]
        ask = "Pernyataan yang pasti benar adalah ………"
    text = f"{intro}\n{lines}\n\n{ask}"
    ex = ("Dengan menerapkan semua syarat, satu-satunya susunan yang mungkin adalah: "
          + ", ".join(f"{k + 1}) {order_names[k]}" for k in range(5)) + ". ")
    if qtype == 0:
        ex += f"Jadi jawabannya {key}."
    elif qtype == 2:
        ex += f"Pernyataan yang pasti benar: {key}."
    else:
        ex += f"Jadi urutannya {key}."
    return dict(sub="Analitis", text=text, correct=key, wrong=wrong[:4], ex=ex)


def generate(pkg):
    rng = random.Random(9900 + pkg)
    names = NAMES[pkg - 1] if pkg - 1 < len(NAMES) else NAMES[0]
    out = []
    ctxs = rng.sample(range(len(CONTEXTS)), 4)
    diffs = ["sedang", "sedang", "sulit", "sulit"]
    for i in range(4):
        nm = names[:]
        rng.shuffle(nm)
        q = question(rng, i + pkg, nm, ctxs[i])
        q["diff"] = diffs[i]
        assert len(set(q["wrong"])) == 4 and q["correct"] not in q["wrong"]
        out.append(q)
    return out


if __name__ == "__main__":
    for p in (2, 3):
        for q in generate(p):
            print(q["text"]); print("KUNCI:", q["correct"], "| salah:", q["wrong"]); print(q["ex"]); print("---")
