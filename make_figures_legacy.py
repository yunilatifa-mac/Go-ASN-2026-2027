import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Circle, Rectangle, Wedge
import numpy as np

OUT = "/home/claude/fig/"
LW = 2.2

def panel(ax, label):
    ax.set_xlim(-1.2, 1.2); ax.set_ylim(-1.2, 1.2); ax.set_aspect("equal")
    ax.set_xticks([]); ax.set_yticks([])
    for s in ax.spines.values():
        s.set_linewidth(1.2)
    ax.set_title(label, fontsize=15, fontweight="bold", pad=6)

def rot(pts, deg):
    t = np.radians(deg); R = np.array([[np.cos(t), -np.sin(t)], [np.sin(t), np.cos(t)]])
    return pts @ R.T

def mirror(pts):
    return pts * np.array([-1, 1])

def poly(ax, pts, fc="white"):
    ax.add_patch(Polygon(pts, closed=True, fc=fc, ec="black", lw=LW))

def regular(n, r=0.8, start=90):
    a = np.radians(start + np.arange(n) * 360 / n)
    return np.c_[r * np.cos(a), r * np.sin(a)]

def figure(rows, fname):
    """rows: list of (row_title, [(label, drawfn), ...])"""
    ncol = max(len(r[1]) for r in rows)
    fig, axes = plt.subplots(len(rows), ncol, figsize=(2.0 * ncol, 2.35 * len(rows)))
    axes = np.atleast_2d(axes)
    for i, (title, items) in enumerate(rows):
        for j in range(ncol):
            ax = axes[i, j]
            if j < len(items):
                lab, fn = items[j]; panel(ax, lab); fn(ax)
            else:
                ax.axis("off")
    plt.tight_layout()
    fig.savefig(OUT + fname, dpi=110, facecolor="white")
    plt.close(fig)

def qmark(ax):
    ax.text(0, 0, "?", ha="center", va="center", fontsize=40, fontweight="bold")

# ---------- 28: rotate 90 cw ----------
ARROW = np.array([[0, 0.9], [0.55, 0.3], [0.2, 0.3], [0.2, -0.9], [-0.2, -0.9], [-0.2, 0.3], [-0.55, 0.3]])
FLAG = np.array([[-0.6, -0.8], [-0.6, 0.8], [0.6, 0.8], [0.6, 0.45], [-0.25, 0.45], [-0.25, 0.1], [0.3, 0.1], [0.3, -0.25], [-0.25, -0.25], [-0.25, -0.8]])  # F shape
q28 = [("Soal", [("1", lambda a: poly(a, ARROW, "black")), ("2", lambda a: poly(a, rot(ARROW, -90), "black")),
                 ("3", lambda a: poly(a, FLAG, "black")), ("?", qmark)]),
       ("Pilihan jawaban", [("A", lambda a: poly(a, rot(FLAG, 90), "black")), ("B", lambda a: poly(a, rot(FLAG, 180), "black")),
                            ("C", lambda a: poly(a, rot(FLAG, -90), "black")), ("D", lambda a: poly(a, mirror(FLAG), "black")),
                            ("E", lambda a: poly(a, rot(mirror(FLAG), -90), "black"))])]
figure(q28, "q28.png")

# ---------- 29: outer/inner swap + colour swap ----------
def sq(ax, s, fc): ax.add_patch(Rectangle((-s, -s), 2 * s, 2 * s, fc=fc, ec="black", lw=LW))
def ci(ax, r, fc): ax.add_patch(Circle((0, 0), r, fc=fc, ec="black", lw=LW))
def tr(ax, r, fc): poly(ax, regular(3, r, 90) + np.array([0, -0.08 * r]), fc)
def combo(outer, ofc, inner, ifc):
    def f(ax):
        outer(ax, 0.85 if outer is not tr else 1.0, ofc); inner(ax, 0.3 if inner is not tr else 0.38, ifc)
    return f
q29 = [("Soal", [("1", combo(sq, "white", ci, "black")), ("2", combo(ci, "black", sq, "white")),
                 ("3", combo(tr, "white", sq, "black")), ("?", qmark)]),
       ("Pilihan jawaban", [("A", combo(sq, "black", tr, "white")), ("B", combo(sq, "white", tr, "black")),
                            ("C", combo(tr, "black", sq, "white")), ("D", combo(sq, "black", ci, "white")),
                            ("E", combo(tr, "white", sq, "black"))])]
figure(q29, "q29.png")

# ---------- 30: sides +1 and colour invert ----------
def rg(n, fc): return lambda a: poly(a, regular(n), fc)
q30 = [("Soal", [("1", rg(3, "white")), ("2", rg(4, "black")), ("3", rg(5, "black")), ("?", qmark)]),
       ("Pilihan jawaban", [("A", rg(6, "black")), ("B", rg(7, "white")), ("C", rg(5, "white")),
                            ("D", rg(6, "white")), ("E", rg(4, "white"))])]
figure(q30, "q30.png")

# ---------- 31: odd one out = mirror ----------
SHAPE = np.array([[-0.5, -0.75], [0.35, -0.75], [0.35, -0.38], [-0.13, -0.38], [-0.13, 0.75], [-0.5, 0.75]])  # L, short foot
def shp(pts, dot):
    def f(ax):
        poly(ax, pts, "white")
        ax.add_patch(Circle(dot, 0.1, fc="black"))
    return f
base_dot = np.array([0.15, -0.565])
def variant(deg, mir=False):
    pts = mirror(SHAPE) if mir else SHAPE
    d = mirror(base_dot[None])[0] if mir else base_dot
    return shp(rot(pts, deg), rot(d[None], deg)[0])
q31 = [("", [("A", variant(0)), ("B", variant(90, True)), ("C", variant(180)), ("D", variant(-90)), ("E", variant(90))])]
figure(q31, "q31.png")

# ---------- 32: dots = sides except E ----------
def dots(n_sides, n_dots):
    def f(ax):
        poly(ax, regular(n_sides, 0.95, 90 if n_sides % 2 else 90 + 180 / n_sides), "white")
        pos = regular(n_dots, 0.38, 90) if n_dots > 1 else np.array([[0, 0]])
        for p in pos: ax.add_patch(Circle(p, 0.09, fc="black"))
    return f
q32 = [("", [("A", dots(3, 3)), ("B", dots(5, 5)), ("C", dots(6, 6)), ("D", dots(4, 4)), ("E", dots(4, 5))])]
figure(q32, "q32.png")

# ---------- 33: quadrants ----------
def quad(shaded):
    def f(ax):
        for k in range(4):
            ax.add_patch(Wedge((0, 0), 0.9, 90 * k, 90 * (k + 1), fc="black" if k in shaded else "white", ec="black", lw=LW))
    return f
q33 = [("", [("A", quad({0, 1})), ("B", quad({1, 2})), ("C", quad({2, 3})), ("D", quad({0, 2})), ("E", quad({3, 0}))])]
figure(q33, "q33.png")

# ---------- 34: dot clockwise + line rotating 45 ----------
CORNERS = {"TL": (-0.7, 0.7), "TR": (0.7, 0.7), "BR": (0.7, -0.7), "BL": (-0.7, -0.7)}
def cell(corner, ang):
    def f(ax):
        ax.add_patch(Rectangle((-0.95, -0.95), 1.9, 1.9, fc="white", ec="black", lw=1.4))
        ax.add_patch(Circle(CORNERS[corner], 0.14, fc="black"))
        t = np.radians(ang); dx, dy = 0.5 * np.cos(t), 0.5 * np.sin(t)
        ax.plot([-dx, dx], [-dy, dy], color="black", lw=3)
    return f
q34 = [("Soal", [("1", cell("TL", 0)), ("2", cell("TR", 45)), ("3", cell("BR", 90)), ("4", cell("BL", 135)), ("?", qmark)]),
       ("Pilihan jawaban", [("A", cell("TL", 0)), ("B", cell("TL", 90)), ("C", cell("TR", 0)), ("D", cell("BL", 0)), ("E", cell("TL", 45))])]
figure(q34, "q34.png")

# ---------- 35: arrow rotating 45 cw, colour alternating ----------
def arr(deg_cw, fc):
    return lambda a: poly(a, rot(ARROW * 0.95, -deg_cw), fc)
q35 = [("Soal", [("1", arr(0, "black")), ("2", arr(45, "white")), ("3", arr(90, "black")), ("4", arr(135, "white")), ("?", qmark)]),
       ("Pilihan jawaban", [("A", arr(180, "white")), ("B", arr(225, "black")), ("C", arr(180, "black")), ("D", arr(90, "white")), ("E", arr(270, "black"))])]
figure(q35, "q35.png")
print("ok")
