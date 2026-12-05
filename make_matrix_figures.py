"""Gambar soal TIU penalaran matriks (31–33) untuk bank soal awal GO ASN 2026."""
import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Circle, Rectangle
import numpy as np

OUT = sys.argv[1]
LW = 2.2
COL = {"white": "white", "black": "black", "gray": "#9aa3ad"}


def regular(n, r, cx=0, cy=0, start=90):
    a = np.radians(start + np.arange(n) * 360 / n)
    return np.c_[cx + r * np.cos(a), cy + r * np.sin(a)]


def shape(ax, kind, cx, cy, r, fc):
    fc = COL[fc]
    if kind == "circle":
        ax.add_patch(Circle((cx, cy), r, fc=fc, ec="black", lw=LW))
    elif kind == "square":
        ax.add_patch(Rectangle((cx - r * .85, cy - r * .85), 1.7 * r, 1.7 * r, fc=fc, ec="black", lw=LW))
    elif kind == "triangle":
        ax.add_patch(Polygon(regular(3, r * 1.1, cx, cy - r * .12), closed=True, fc=fc, ec="black", lw=LW))


def cell(ax, label, fn, title_size=14):
    ax.set_xlim(-1.2, 1.2); ax.set_ylim(-1.2, 1.2); ax.set_aspect("equal")
    ax.set_xticks([]); ax.set_yticks([])
    for s in ax.spines.values():
        s.set_linewidth(1.2)
    if label:
        ax.set_title(label, fontsize=title_size, fontweight="bold", pad=5)
    fn(ax)


def qmark(ax):
    ax.text(0, 0, "?", ha="center", va="center", fontsize=40, fontweight="bold")


def many(kind, n, fc="white"):
    pos = {1: [(0, 0)], 2: [(-.5, 0), (.5, 0)], 3: [(-.6, -.42), (.6, -.42), (0, .5)], 4: [(-.5, -.5), (.5, -.5), (-.5, .5), (.5, .5)]}[n]
    r = .45 if n == 1 else .33
    return lambda ax: [shape(ax, kind, x, y, r, fc) for x, y in pos]


def lines(*items):
    def f(ax):
        for it in items:
            if it == "circle":
                ax.add_patch(Circle((0, 0), .6, fc="none", ec="black", lw=LW))
            else:
                d = {"v": [(0, -.8), (0, .8)], "h": [(-.8, 0), (.8, 0)], "d1": [(-.65, .65), (.65, -.65)], "d2": [(-.65, -.65), (.65, .65)]}[it]
                ax.plot([d[0][0], d[1][0]], [d[0][1], d[1][1]], color="black", lw=3)
    return f


def build(matrix, options, fname):
    # matriks 3x3 di atas, lima pilihan jawaban di bawah (ukuran sel sama)
    W, H = 9.0, 7.6
    fig = plt.figure(figsize=(W, H))
    c = 1.25 / W   # lebar sel (fraksi)
    ch = 1.25 / H
    gap = .06 / W
    x0 = .5 - (3 * c + 2 * gap) / 2
    for i in range(3):
        for j in range(3):
            ax = fig.add_axes([x0 + j * (c + gap), 1 - .03 - (i + 1) * ch - i * (.06 / H), c, ch])
            cell(ax, "", matrix[i][j])
    bottom = 1 - .03 - 3 * ch - 2 * (.06 / H)
    fig.text(.5, bottom - .35 / H, "Pilihan jawaban", ha="center", fontsize=14, style="italic")
    oy = bottom - .75 / H - ch
    ox0 = .5 - (5 * c + 4 * (.35 / W)) / 2
    for k, (lab, fn) in enumerate(options):
        ax = fig.add_axes([ox0 + k * (c + .35 / W), oy, c, ch])
        cell(ax, lab, fn)
    fig.savefig(OUT + "/" + fname, dpi=110, facecolor="white", bbox_inches="tight")
    plt.close(fig)


# 31: baris = jenis bangun, kolom = jumlah 1-2-3
build([[many("circle", 1), many("circle", 2), many("circle", 3)],
       [many("square", 1), many("square", 2), many("square", 3)],
       [many("triangle", 1), many("triangle", 2), qmark]],
      [("A", many("square", 3)), ("B", many("triangle", 3)), ("C", many("triangle", 2)),
       ("D", many("circle", 3)), ("E", many("triangle", 4))], "q31m.png")

# 32: tiap baris memuat ketiga bangun (latin square), warna per baris
one = lambda k, c: many(k, 1, c)
build([[one("circle", "white"), one("square", "white"), one("triangle", "white")],
       [one("square", "black"), one("triangle", "black"), one("circle", "black")],
       [one("triangle", "gray"), one("circle", "gray"), qmark]],
      [("A", one("square", "black")), ("B", one("circle", "gray")), ("C", one("triangle", "gray")),
       ("D", one("square", "gray")), ("E", one("square", "white"))], "q32m.png")

# 33: kolom 3 = gabungan kolom 1 dan kolom 2
build([[lines("v"), lines("h"), lines("v", "h")],
       [lines("d1"), lines("d2"), lines("d1", "d2")],
       [lines("circle"), lines("v"), qmark]],
      [("A", lines("circle", "h")), ("B", lines("circle")), ("C", lines("v")),
       ("D", lines("circle", "d1", "d2")), ("E", lines("circle", "v"))], "q33m.png")
print("ok")
