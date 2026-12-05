"""Generator soal TIU figural (analogi 3, penalaran matriks 3, serial 2) per paket.

Setiap gambar dibangun dari spesifikasi (tuple) sehingga kunci jawaban dihitung,
bukan ditebak. Pilihan pengecoh dijamin berbeda dari kunci dan satu sama lain.
"""
import random
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Circle, Rectangle, Wedge
import numpy as np

LW = 2.2
FILL = {"putih": "white", "hitam": "black", "abu": "#9aa3ad"}
INV = {"putih": "hitam", "hitam": "putih", "abu": "abu"}
KIND_NAME = {"circle": "lingkaran", "square": "persegi", "triangle": "segitiga", "diamond": "belah ketupat"}
LBL = "ABCDE"


# ---------------------------------------------------------------- gambar dasar
def regular(n, r, cx=0.0, cy=0.0, start=90.0):
    a = np.radians(start + np.arange(n) * 360 / n)
    return np.c_[cx + r * np.cos(a), cy + r * np.sin(a)]


def rot(pts, deg):
    t = np.radians(deg)
    R = np.array([[np.cos(t), -np.sin(t)], [np.sin(t), np.cos(t)]])
    return pts @ R.T


def shape(ax, kind, cx, cy, r, fill):
    fc = FILL[fill]
    if kind == "circle":
        ax.add_patch(Circle((cx, cy), r, fc=fc, ec="black", lw=LW))
    elif kind == "square":
        ax.add_patch(Rectangle((cx - r * .85, cy - r * .85), 1.7 * r, 1.7 * r, fc=fc, ec="black", lw=LW))
    elif kind == "triangle":
        ax.add_patch(Polygon(regular(3, r * 1.1, cx, cy - r * .12), closed=True, fc=fc, ec="black", lw=LW))
    elif kind == "diamond":
        ax.add_patch(Polygon(regular(4, r * 1.05, cx, cy), closed=True, fc=fc, ec="black", lw=LW))


ARROW = np.array([[0, 0.9], [0.5, 0.3], [0.18, 0.3], [0.18, -0.85], [-0.18, -0.85], [-0.18, 0.3], [-0.5, 0.3]])
POS = {1: [(0, 0)], 2: [(-.5, 0), (.5, 0)], 3: [(-.55, -.42), (.55, -.42), (0, .5)],
       4: [(-.5, -.5), (.5, -.5), (-.5, .5), (.5, .5)], 5: [(-.55, -.55), (.55, -.55), (-.55, .55), (.55, .55), (0, 0)],
       6: [(-.6, -.5), (0, -.5), (.6, -.5), (-.6, .5), (0, .5), (.6, .5)]}
CORNER = [(-.6, .6), (.6, .6), (.6, -.6), (-.6, -.6)]  # kiri atas, kanan atas, kanan bawah, kiri bawah (searah jarum jam)
LINES = {"v": [(0, -.85), (0, .85)], "h": [(-.85, 0), (.85, 0)], "d1": [(-.65, .65), (.65, -.65)], "d2": [(-.65, -.65), (.65, .65)]}


def draw(ax, spec):
    t = spec[0]
    if t == "q":
        ax.text(0, 0, "?", ha="center", va="center", fontsize=40, fontweight="bold")
    elif t == "nest":
        _, ok, of, ik, inf = spec
        shape(ax, ok, 0, 0, .95, of)
        shape(ax, ik, 0, -.03 if ik == "triangle" else 0, .4, inf)
    elif t == "arrow":
        _, ang, fill = spec
        ax.add_patch(Polygon(rot(ARROW, ang), closed=True, fc=FILL[fill], ec="black", lw=LW))
    elif t == "many":
        _, kind, n, fill = spec
        r = .45 if n == 1 else (.33 if n <= 4 else .26)
        for x, y in POS[n]:
            shape(ax, kind, x, y, r, fill)
    elif t == "poly":
        _, n, fill = spec
        ax.add_patch(Polygon(regular(n, .85), closed=True, fc=FILL[fill], ec="black", lw=LW))
    elif t == "lines":
        for it in sorted(spec[1]):
            if it == "circle":
                ax.add_patch(Circle((0, 0), .6, fc="none", ec="black", lw=LW + .6))
            else:
                (x1, y1), (x2, y2) = LINES[it]
                ax.plot([x1, x2], [y1, y2], color="black", lw=3)
    elif t == "dot":  # persegi dengan titik di salah satu sudut
        _, corners, fill = spec
        ax.add_patch(Rectangle((-.95, -.95), 1.9, 1.9, fc="white", ec="black", lw=LW))
        for c in corners:
            ax.add_patch(Circle(CORNER[c], .22, fc=FILL[fill], ec="black", lw=LW))
    elif t == "pie":  # lingkaran 4 juring; spec[1] = kumpulan juring berwarna (0=kanan atas, searah jarum jam)
        ax.add_patch(Circle((0, 0), .9, fc="white", ec="black", lw=LW))
        for q in spec[1]:
            ax.add_patch(Wedge((0, 0), .9, 90 - 90 * (q + 1), 90 - 90 * q, fc="black", ec="black", lw=LW))
        ax.plot([-.9, .9], [0, 0], color="black", lw=1.5)
        ax.plot([0, 0], [-.9, .9], color="black", lw=1.5)


def panel(ax, label):
    ax.set_xlim(-1.2, 1.2); ax.set_ylim(-1.2, 1.2); ax.set_aspect("equal")
    ax.set_xticks([]); ax.set_yticks([])
    for s in ax.spines.values():
        s.set_linewidth(1.2)
    if label:
        ax.set_title(label, fontsize=15, fontweight="bold", pad=6)


def render_rows(top, options, path):
    """top: list (label, spec) baris soal; options: 5 spec pilihan A–E."""
    ncol = max(len(top), 5)
    fig, axes = plt.subplots(2, ncol, figsize=(2.0 * ncol, 4.7))
    for j in range(ncol):
        ax = axes[0, j]
        if j < len(top):
            panel(ax, top[j][0]); draw(ax, top[j][1])
        else:
            ax.axis("off")
        ax = axes[1, j]
        if j < 5:
            panel(ax, LBL[j]); draw(ax, options[j])
        else:
            ax.axis("off")
    plt.tight_layout()
    fig.savefig(path, dpi=110, facecolor="white")
    plt.close(fig)


def render_matrix(matrix, options, path):
    W, H = 9.0, 7.6
    fig = plt.figure(figsize=(W, H))
    c, ch, gap = 1.25 / W, 1.25 / H, .06 / W
    x0 = .5 - (3 * c + 2 * gap) / 2
    for i in range(3):
        for j in range(3):
            ax = fig.add_axes([x0 + j * (c + gap), 1 - .03 - (i + 1) * ch - i * (.06 / H), c, ch])
            panel(ax, ""); draw(ax, matrix[i][j])
    bottom = 1 - .03 - 3 * ch - 2 * (.06 / H)
    fig.text(.5, bottom - .35 / H, "Pilihan jawaban", ha="center", fontsize=14, style="italic")
    oy = bottom - .75 / H - ch
    ox0 = .5 - (5 * c + 4 * (.35 / W)) / 2
    for k in range(5):
        ax = fig.add_axes([ox0 + k * (c + .35 / W), oy, c, ch])
        panel(ax, LBL[k]); draw(ax, options[k])
    fig.savefig(path, dpi=110, facecolor="white", bbox_inches="tight")
    plt.close(fig)


# ---------------------------------------------------------------- utilitas
def place(rng, key, distractors):
    """Acak posisi kunci; kembalikan (daftar 5 opsi, huruf kunci)."""
    ds = []
    for d in distractors:
        if d != key and d not in ds:
            ds.append(d)
    assert len(ds) >= 4, (key, distractors)
    ds = ds[:4]
    pos = rng.randrange(5)
    opts = ds[:pos] + [key] + ds[pos:]
    assert len(set(opts)) == 5
    return opts, LBL[pos]


def norm(a):
    return a % 360


ANALOGI_Q = "Gambar 1 berhubungan dengan gambar 2. Dengan pola yang sama, gambar 3 berhubungan dengan gambar ………"
MATRIX_Q = "Perhatikan matriks gambar berikut. Gambar yang tepat untuk mengisi kotak bertanda \"?\" adalah ………"
SERIAL_Q = "Lanjutan dari pola gambar berikut adalah ………"


# ---------------------------------------------------------------- analogi
def analogi(rng, kind):
    kinds = ["circle", "square", "triangle", "diamond"]
    if kind in ("swap", "invert", "swapinv"):
        def T(s, k=kind):
            _, ok, of, ik, inf = s
            if k == "swap":
                return ("nest", ik, of, ok, inf)
            if k == "invert":
                return ("nest", ok, INV[of], ik, INV[inf])
            return ("nest", ik, INV[of], ok, INV[inf])
        while True:
            a = rng.sample(kinds, 2); b = rng.sample(kinds, 2)
            f1 = rng.choice([("putih", "hitam"), ("hitam", "putih"), ("abu", "putih"), ("putih", "abu")])
            f3 = rng.choice([("putih", "hitam"), ("hitam", "putih")])
            s1 = ("nest", a[0], f1[0], a[1], f1[1]); s3 = ("nest", b[0], f3[0], b[1], f3[1])
            if set(a) != set(b) and T(s1) != s1:
                break
        key = T(s3)
        _, ok, of, ik, inf = s3
        cand = [s3, ("nest", ik, of, ok, inf), ("nest", ok, INV[of], ik, INV[inf]), ("nest", ik, INV[of], ok, INV[inf]),
                ("nest", ik, of, ok, "abu"), ("nest", ok, inf, ik, of), ("nest", ik, "abu", ok, inf),
                ("nest", rng.choice([k for k in kinds if k not in (ok, ik)]), key[2], key[3], key[4])]
        rng.shuffle(cand)
        ex = {"swap": "Bangun luar dan bangun dalam bertukar posisi, sedangkan warnanya tetap mengikuti posisi (warna bangun luar tetap, warna bangun dalam tetap).",
              "invert": "Bentuk dan posisi bangun tetap, tetapi semua warna dibalik (putih menjadi hitam, hitam menjadi putih, abu-abu tetap).",
              "swapinv": "Bangun luar dan bangun dalam bertukar posisi sekaligus warnanya dibalik (putih ↔ hitam, abu-abu tetap)."}[kind]
        top = [("1", s1), ("2", T(s1)), ("3", s3), ("?", ("q",))]
    elif kind in ("rot90", "rot180", "rotccw"):
        d = {"rot90": -90, "rot180": 180, "rotccw": 90}[kind]
        a1 = rng.choice([0, 45, 90, 135, 180, 225, 270, 315])
        a3 = rng.choice([x for x in range(0, 360, 45) if x not in (a1, norm(a1 + d))])
        fill = rng.choice(["hitam", "putih", "abu"])
        s1 = ("arrow", a1, fill); s3 = ("arrow", a3, fill)
        key = ("arrow", norm(a3 + d), fill)
        cand = [("arrow", norm(a3 + x), fill) for x in (0, 45, 90, -90, 180, -45, 135)] + [("arrow", norm(a3 + d), INV[fill] if fill != "abu" else "hitam")]
        rng.shuffle(cand)
        top = [("1", s1), ("2", ("arrow", norm(a1 + d), fill)), ("3", s3), ("?", ("q",))]
        ex = {"rot90": "Gambar diputar 90° searah jarum jam. Panah pada gambar 3 diputar 90° searah jarum jam.",
              "rot180": "Gambar diputar 180° (berbalik arah). Panah pada gambar 3 diputar 180°.",
              "rotccw": "Gambar diputar 90° berlawanan arah jarum jam. Panah pada gambar 3 diputar 90° berlawanan arah jarum jam."}[kind]
    elif kind == "count":
        k1, k3 = rng.sample(kinds, 2)
        n1 = rng.choice([1, 2, 3]); n3 = rng.choice([x for x in (1, 2, 3, 4) if x != n1])
        f = rng.choice(["putih", "hitam"])
        s1 = ("many", k1, n1, f); s3 = ("many", k3, n3, f)
        top = [("1", s1), ("2", ("many", k1, n1 + 2, INV[f])), ("3", s3), ("?", ("q",))]
        key = ("many", k3, n3 + 2, INV[f])
        cand = [("many", k3, n3 + 2, f), ("many", k3, n3 + 1, INV[f]), ("many", k3, min(n3 + 3, 6), INV[f]),
                ("many", k1, n3 + 2, INV[f]), s3, ("many", k3, n3, INV[f])]
        rng.shuffle(cand)
        ex = "Jumlah bangun bertambah 2 dan warnanya dibalik. Gambar 3 berisi %d %s %s, sehingga jawabannya %d %s %s." % (
            n3, KIND_NAME[k3], f, n3 + 2, KIND_NAME[k3], INV[f])
    elif kind == "poly":
        n1 = rng.choice([3, 4, 5]); n3 = rng.choice([x for x in (3, 4, 5, 6) if x != n1])
        f = rng.choice(["putih", "hitam", "abu"])
        s1 = ("poly", n1, f); s3 = ("poly", n3, "hitam" if f == "putih" else "putih")
        top = [("1", s1), ("2", ("poly", n1 + 2, f)), ("3", s3), ("?", ("q",))]
        key = ("poly", n3 + 2, s3[2])
        cand = [("poly", n3 + 1, s3[2]), ("poly", n3 + 3, s3[2]), ("poly", n3 + 2, INV[s3[2]]), s3, ("poly", n3 + 2, "abu")]
        rng.shuffle(cand)
        ex = "Banyak sisi bangun bertambah 2 dan warnanya tetap. Gambar 3 bersisi %d, jadi jawabannya bangun bersisi %d dengan warna yang sama." % (n3, n3 + 2)
    opts, k = place(rng, key, cand)
    return top, opts, k, ex


# ---------------------------------------------------------------- matriks
def matriks(rng, kind):
    kinds = ["circle", "square", "triangle", "diamond"]
    if kind == "count":
        ks = rng.sample(kinds, 3); f = rng.choice(["putih", "hitam", "abu"])
        start = rng.choice([1, 2])
        M = [[("many", ks[i], start + j, f) for j in range(3)] for i in range(3)]
        key = M[2][2]
        cand = [("many", ks[2], start + 1, f), ("many", ks[1], start + 2, f), ("many", ks[2], start + 3, f),
                ("many", ks[0], start + 2, f), ("many", ks[2], start + 2, INV[f] if f != "abu" else "hitam")]
        ex = "Setiap baris berisi jenis bangun yang sama, dan dari kiri ke kanan jumlahnya bertambah satu (%d, %d, %d). Baris ketiga berisi %s, sehingga kotak kosong berisi %d %s." % (
            start, start + 1, start + 2, KIND_NAME[ks[2]], start + 2, KIND_NAME[ks[2]])
    elif kind == "latin":
        ks = rng.sample(kinds, 3); fills = rng.sample(["putih", "hitam", "abu"], 3)
        sh = rng.choice([1, 2])
        M = [[("many", ks[(j + sh * i) % 3], 1, fills[i]) for j in range(3)] for i in range(3)]
        key = M[2][2]
        others = [k for k in ks if k != key[1]]
        cand = [("many", others[0], 1, fills[2]), ("many", others[1], 1, fills[2]), ("many", key[1], 1, fills[0]),
                ("many", key[1], 1, fills[1]), ("many", key[1], 2, fills[2])]
        ex = "Setiap baris dan setiap kolom memuat %s, %s, dan %s masing-masing satu kali, sedangkan warna ditentukan oleh baris. Baris ketiga berwarna %s dan belum memiliki %s." % (
            KIND_NAME[ks[0]], KIND_NAME[ks[1]], KIND_NAME[ks[2]], fills[2], KIND_NAME[key[1]])
    elif kind in ("overlay", "xor"):
        items = ["v", "h", "d1", "d2", "circle"]
        while True:
            rows = []
            for _ in range(3):
                a = frozenset(rng.sample(items, rng.choice([1, 2])))
                b = frozenset(rng.sample(items, rng.choice([1, 2])))
                c = (a | b) if kind == "overlay" else (a ^ b)
                if a != b and c and c not in (a, b):
                    rows.append((a, b, c))
            if len({r[2] for r in rows}) == 3 and (kind == "overlay" or any(r[0] & r[1] for r in rows)):
                break
        M = [[("lines", x) for x in r] for r in rows]
        a, b, c = rows[2]
        key = ("lines", c)
        cand = [("lines", a | b), ("lines", a ^ b), ("lines", a), ("lines", b), ("lines", a & b if a & b else frozenset(["h", "v"]))]
        for extra in items:
            cand.append(("lines", c ^ frozenset([extra])))
        cand = [x for x in cand if x[1]]
        if kind == "overlay":
            ex = "Gambar kolom ketiga adalah gabungan (tumpukan) gambar kolom pertama dan kolom kedua pada baris yang sama."
        else:
            ex = "Gambar kolom ketiga adalah gabungan kolom pertama dan kedua, tetapi garis/bagian yang sama pada kedua gambar dihilangkan."
    elif kind == "rotate":
        f = rng.choice(["hitam", "abu", "putih"])
        d = rng.choice([90, -90, 45])
        starts = rng.sample(range(0, 360, 45), 3)
        M = [[("arrow", norm(starts[i] + d * j), f) for j in range(3)] for i in range(3)]
        key = M[2][2]
        cand = [("arrow", norm(key[1] + x), f) for x in (45, 90, 180, -90, -45)] + [("arrow", key[1], INV[f] if f != "abu" else "hitam")]
        arah = {90: "90° berlawanan arah jarum jam", -90: "90° searah jarum jam", 45: "45° berlawanan arah jarum jam"}[d]
        ex = "Pada setiap baris, panah diputar %s dari satu kotak ke kotak berikutnya. Panah di kotak kosong adalah panah kotak tengah baris ketiga yang diputar %s." % (arah, arah)
    M[2][2] = ("q",)
    rng.shuffle(cand)
    opts, k = place(rng, key, cand)
    return M, opts, k, ex


# ---------------------------------------------------------------- serial
def serial(rng, kind):
    if kind == "arrow":
        d = rng.choice([-45, 45, -90])
        a0 = rng.choice(range(0, 360, 45)); f = rng.choice(["hitam", "abu"])
        seq = [("arrow", norm(a0 + d * i), f) for i in range(5)]
        key = seq[4]
        cand = [("arrow", norm(key[1] + x), f) for x in (45, -45, 90, 180, -90)]
        arah = {-45: "45° searah jarum jam", 45: "45° berlawanan arah jarum jam", -90: "90° searah jarum jam"}[d]
        ex = "Panah berputar %s pada setiap langkah. Gambar kelima adalah panah gambar keempat yang diputar %s." % (arah, arah)
    elif kind == "dot":
        c0 = rng.randrange(4); step = rng.choice([1, 3])
        f = rng.choice(["hitam", "abu"])
        seq = [("dot", ((c0 + step * i) % 4,), f) for i in range(5)]
        key = seq[4]
        cand = [("dot", (c,), f) for c in range(4)] + [("dot", (key[1][0], (key[1][0] + 2) % 4), f), ("dot", key[1], "putih")]
        arah = "searah" if step == 1 else "berlawanan arah"
        ex = "Titik berpindah satu sudut %s jarum jam pada setiap langkah, sehingga pada gambar kelima titik berada di sudut berikutnya sesuai arah tersebut." % arah
    elif kind == "poly":
        n0 = rng.choice([3, 4]); fills = rng.choice([["putih", "hitam"], ["hitam", "abu"], ["abu", "putih"]])
        seq = [("poly", n0 + i, fills[i % 2]) for i in range(5)]
        key = seq[4]
        cand = [("poly", n0 + 4, fills[1]), ("poly", n0 + 5, fills[0]), ("poly", n0 + 3, fills[0]), ("poly", n0 + 4, INV[fills[0]] if fills[0] != "abu" else "hitam"),
                ("poly", n0 + 5, fills[1]), ("poly", n0 + 3, fills[1])]
        ex = "Banyak sisi bertambah satu (%d, %d, %d, %d) dan warnanya berselang-seling %s–%s. Gambar kelima bersisi %d dan berwarna %s." % (
            n0, n0 + 1, n0 + 2, n0 + 3, fills[0], fills[1], n0 + 4, fills[0])
    elif kind == "pie":
        q0 = rng.randrange(4)
        seq = [("pie", frozenset([(q0 + i) % 4] + ([(q0 + i + 2) % 4] if i % 2 else []))) for i in range(5)]
        key = seq[4]
        k = (q0 + 4) % 4
        cand = [("pie", frozenset([(k + 1) % 4])), ("pie", frozenset([(k + 3) % 4])), ("pie", frozenset([k, (k + 2) % 4])),
                ("pie", frozenset([(k + 2) % 4])), ("pie", frozenset([k, (k + 1) % 4]))]
        ex = "Juring hitam berpindah satu bagian searah jarum jam setiap langkah, dan pada langkah genap muncul juring hitam tambahan di seberangnya. Gambar kelima (langkah ganjil) hanya memiliki satu juring hitam pada posisi berikutnya."
    elif kind == "count":
        kinds = rng.sample(["circle", "square", "triangle"], 2)
        seq = [("many", kinds[i % 2], i + 1, "hitam") for i in range(5)]
        key = seq[4]
        cand = [("many", kinds[1], 5, "hitam"), ("many", kinds[0], 6, "hitam"), ("many", kinds[0], 4, "hitam"),
                ("many", kinds[0], 5, "putih"), ("many", kinds[1], 6, "hitam")]
        ex = "Jumlah bangun bertambah satu setiap langkah dan jenis bangunnya berselang-seling (%s, %s). Gambar kelima berisi 5 %s." % (
            KIND_NAME[kinds[0]], KIND_NAME[kinds[1]], KIND_NAME[kinds[0]])
    rng.shuffle(cand)
    opts, k = place(rng, key, cand)
    top = [(str(i + 1), s) for i, s in enumerate(seq[:4])] + [("?", ("q",))]
    return top, opts, k, ex


AN_KINDS = ["swap", "invert", "swapinv", "rot90", "rot180", "rotccw", "count", "poly"]
MX_KINDS = ["count", "latin", "overlay", "xor", "rotate"]
SR_KINDS = ["arrow", "dot", "poly", "pie", "count"]


def generate(pkg, outdir):
    rng = random.Random(2026_00 + pkg)
    out = []
    an = rng.sample(AN_KINDS, 3)
    diff = ["mudah", "sedang", "sulit"]
    for i, k in enumerate(an):
        top, opts, key, ex = analogi(rng, k)
        fn = f"p{pkg:02d}_analogi{i + 1}.png"
        render_rows(top, opts, f"{outdir}/{fn}")
        out.append(dict(sub="Analogi", diff=diff[i], text=ANALOGI_Q, image=f"/soal/{fn}", key=key, ex=ex))
    mx = rng.sample(MX_KINDS, 3)
    for i, k in enumerate(mx):
        M, opts, key, ex = matriks(rng, k)
        fn = f"p{pkg:02d}_matriks{i + 1}.png"
        render_matrix(M, opts, f"{outdir}/{fn}")
        out.append(dict(sub="Penalaran Matriks", diff=diff[i], text=MATRIX_Q, image=f"/soal/{fn}", key=key, ex=ex))
    sr = rng.sample(SR_KINDS, 2)
    for i, k in enumerate(sr):
        top, opts, key, ex = serial(rng, k)
        fn = f"p{pkg:02d}_serial{i + 1}.png"
        render_rows(top, opts, f"{outdir}/{fn}")
        out.append(dict(sub="Serial", diff=["sedang", "sulit"][i], text=SERIAL_Q, image=f"/soal/{fn}", key=key, ex=ex))
    return out


if __name__ == "__main__":
    import sys, json
    outdir = sys.argv[1]
    for p in range(2, 11):
        qs = generate(p, outdir)
        print(p, [(q["sub"], q["key"]) for q in qs])
