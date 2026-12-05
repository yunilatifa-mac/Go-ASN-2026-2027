"""Generator soal TIU numerik per paket: berhitung 4, soal cerita 4, deret angka 4,
perbandingan kuantitatif 3. Semua kunci dihitung oleh program."""
import random
from fractions import Fraction


def fmt(x):
    """Format angka gaya Indonesia: 12.500 ; 2,5"""
    if isinstance(x, Fraction):
        if x.denominator == 1:
            x = int(x)
        else:
            x = float(x)
    if isinstance(x, float) and x.is_integer():
        x = int(x)
    if isinstance(x, int):
        s = f"{abs(x):,}".replace(",", ".")
        return ("−" if x < 0 else "") + s
    s = f"{x:,.2f}".rstrip("0").rstrip(".")
    s = s.replace(",", "_").replace(".", ",").replace("_", ".")
    return s.replace("-", "−")


def rp(x):
    return "Rp" + fmt(x)


def distract(rng, key, spread, n=4, fmtf=fmt, extra=()):
    out = []
    for e in extra:
        if e != key and e not in out and (not isinstance(e, (int, float)) or e > 0):
            out.append(e)
    tries = 0
    while len(out) < n + 2 and tries < 200:
        tries += 1
        d = key + rng.choice([-1, 1]) * rng.randint(1, 4) * spread
        if d > 0 and d != key and d not in out:
            out.append(d)
    rng.shuffle(out)
    return [fmtf(x) for x in out[:n]]


# ------------------------------------------------------------------ berhitung
def b_percent(rng):
    a = rng.choice([15, 20, 25, 35, 45, 60, 75]); b = rng.choice([80, 120, 160, 240, 360, 480])
    while (a * b) % 100: b += 40
    c, d = rng.choice([(2, 3), (3, 4), (2, 5), (3, 8), (5, 6)]); e = d * rng.randint(6, 30)
    f = rng.randint(10, 60)
    key = a * b // 100 + c * e // d - f
    t = f"Hasil dari {a}% × {fmt(b)} + {c}/{d} × {fmt(e)} − {f} adalah ………"
    ex = f"{a}% × {fmt(b)} = {fmt(a * b // 100)}; {c}/{d} × {fmt(e)} = {fmt(c * e // d)}. Jadi {fmt(a * b // 100)} + {fmt(c * e // d)} − {f} = {fmt(key)}."
    return t, key, distract(rng, key, 5, extra=[key + 2 * f, a * b // 100 + c * e // d]), ex


def b_root(rng):
    r = rng.choice([14, 16, 18, 21, 24, 26, 28, 32, 35]); s = rng.choice([11, 12, 13, 15, 17, 19]); c = rng.choice([3, 4, 5, 6])
    key = r + s * s - c ** 3
    t = f"Hasil dari √{fmt(r * r)} + {s}² − {c}³ adalah ………"
    ex = f"√{fmt(r * r)} = {r}; {s}² = {s * s}; {c}³ = {c ** 3}. Jadi {r} + {s * s} − {c ** 3} = {fmt(key)}."
    return t, key, distract(rng, key, 3, extra=[r + s * s - c * c, r * 2 + s * s - c ** 3]), ex


def b_factor(rng):
    a = rng.randint(37, 89); b = rng.randint(11, a - 9); c = rng.choice([2, 3, 4, 5])
    key = (a + b) * c
    t = f"Nilai dari ({a}² − {b}²) : ({a} − {b}) × {c} adalah ………"
    ex = f"Gunakan a² − b² = (a + b)(a − b), sehingga ({a}² − {b}²) : ({a} − {b}) = {a} + {b} = {a + b}. Kemudian {a + b} × {c} = {fmt(key)}."
    return t, key, distract(rng, key, c, extra=[(a - b) * c, a + b + c]), ex


def b_decimal(rng):
    A = 4 * rng.randint(30, 150); B = 2 * rng.randint(20, 90); C = 4 * rng.randint(10, 60)
    key = Fraction(A, 4) + Fraction(3, 2) * B - Fraction(3, 4) * C
    t = f"Hasil dari 0,25 × {fmt(A)} + 1,5 × {fmt(B)} − 0,75 × {fmt(C)} adalah ………"
    ex = f"0,25 × {fmt(A)} = {fmt(A // 4)}; 1,5 × {fmt(B)} = {fmt(3 * B // 2)}; 0,75 × {fmt(C)} = {fmt(3 * C // 4)}. Jadi {fmt(A // 4)} + {fmt(3 * B // 2)} − {fmt(3 * C // 4)} = {fmt(key)}."
    key = int(key)
    return t, key, distract(rng, key, 6, extra=[key + 2 * (3 * C // 4)]), ex


def b_partof(rng):
    p, q = rng.choice([(3, 5), (2, 3), (3, 4), (4, 7), (5, 8)])
    n = q * rng.randint(8, 40) * 5
    pct = rng.choice([20, 30, 40, 60])
    while (pct * n) % 100:
        n += q * 5
    K = p * n // q
    key = pct * n // 100
    t = f"Jika {p}/{q} dari suatu bilangan adalah {fmt(K)}, maka {pct}% dari bilangan tersebut adalah ………"
    ex = f"Bilangan tersebut = {fmt(K)} × {q}/{p} = {fmt(n)}. Maka {pct}% × {fmt(n)} = {fmt(key)}."
    return t, key, distract(rng, key, 10, extra=[pct * K // 100]), ex


def b_linear(rng):
    x = rng.randint(3, 15); a = rng.randint(5, 11); c = rng.randint(1, a - 2)
    b = rng.randint(4, 30); d = (a - c) * x - b
    if d <= 0:
        d, b = d + 40, b - 40
    cx = "x" if c == 1 else f"{c}x"
    t = f"Nilai x yang memenuhi persamaan {a}x − {b} = {cx} + {d} adalah ………" if b > 0 else f"Nilai x yang memenuhi persamaan {a}x + {-b} = {cx} + {d} adalah ………"
    ex = f"Pindahkan suku x ke ruas kiri dan konstanta ke ruas kanan: {a - c}x = {d} + {b} = {d + b}, sehingga x = {fmt(x)}." if b > 0 else f"{a - c}x = {d} − {-b} = {d + b}, sehingga x = {fmt(x)}."
    return t, x, distract(rng, x, 1, extra=[x + 2, x - 2]), ex


def b_increase(rng):
    base = rng.choice([240, 320, 460, 560, 640, 720, 840]); p = rng.choice([15, 25, 30, 35, 45])
    key = base + base * p // 100
    t = f"Bilangan yang {p}% lebih besar daripada {fmt(base)} adalah ………"
    ex = f"{p}% dari {fmt(base)} = {fmt(base * p // 100)}. Bilangan yang {p}% lebih besar = {fmt(base)} + {fmt(base * p // 100)} = {fmt(key)}."
    return t, key, distract(rng, key, 10, extra=[base * p // 100, base - base * p // 100]), ex


BERHITUNG = [b_percent, b_root, b_factor, b_decimal, b_partof, b_linear, b_increase]


# ------------------------------------------------------------------ soal cerita
def c_work(rng):
    a, b = rng.choice([(6, 3), (12, 6), (10, 15), (20, 30), (12, 24), (15, 10), (30, 20), (21, 28), (24, 12), (36, 18), (40, 24)])
    key = a * b // (a + b)
    t = f"Seorang pegawai dapat menyelesaikan input data arsip dalam {a} hari, sedangkan rekannya dapat menyelesaikannya dalam {b} hari. Jika keduanya bekerja bersama-sama, pekerjaan tersebut selesai dalam ……… hari."
    ex = f"Dalam sehari keduanya menyelesaikan 1/{a} + 1/{b} = {a + b}/{a * b} bagian. Waktu bersama = {a * b}/{a + b} = {key} hari."
    return t, key, [f"{x} hari" for x in distract(rng, key, 1, extra=[(a + b) // 2, abs(a - b)])], ex, lambda k: f"{k} hari"


def c_meet(rng):
    v1, v2 = rng.choice([(60, 40), (55, 45), (70, 50), (65, 55), (48, 52), (75, 45)])
    hours = rng.choice([Fraction(3, 2), Fraction(5, 2), Fraction(2), Fraction(3), Fraction(9, 4), Fraction(7, 4)])
    D = int((v1 + v2) * hours)
    start = rng.choice([6, 7, 8])
    mins = int(hours * 60)
    h, m = start + mins // 60, mins % 60
    key = f"{h:02d}.{m:02d}"
    alt = [f"{h:02d}.{(m + 30) % 60:02d}" if m + 30 < 60 else f"{h + 1:02d}.{(m + 30) % 60:02d}",
           f"{h - 1:02d}.{m:02d}", f"{h + 1:02d}.{m:02d}", f"{h:02d}.{(m + 15) % 60:02d}" if m + 15 < 60 else f"{h + 1:02d}.{(m + 15) % 60:02d}",
           f"{h:02d}.{(m - 15) % 60:02d}" if m >= 15 else f"{h - 1:02d}.{(m + 45):02d}"]
    alt = [a for a in dict.fromkeys(alt) if a != key][:4]
    t = (f"Jarak kota A dan kota B adalah {D} km. Mobil dinas dari kota A melaju dengan kecepatan rata-rata {v1} km/jam menuju kota B, "
         f"dan pada saat yang sama mobil lain dari kota B melaju {v2} km/jam menuju kota A. Jika keduanya berangkat pukul {start:02d}.00, "
         f"mereka akan berpapasan pada pukul ………")
    dur = f"{mins // 60} jam" + (f" {mins % 60} menit" if mins % 60 else "")
    ex = f"Waktu berpapasan = jarak : jumlah kecepatan = {D} : ({v1} + {v2}) = {fmt(float(hours))} jam = {dur}. Jadi pukul {start:02d}.00 + {dur} = pukul {key}."
    return t, key, alt, ex, None


def c_discount(rng):
    P = rng.choice([200_000, 240_000, 360_000, 400_000, 480_000, 500_000, 800_000])
    d1, d2 = rng.choice([(20, 10), (25, 20), (30, 10), (20, 15), (10, 10), (40, 25)])
    after1 = P * (100 - d1) // 100
    key = after1 * (100 - d2) // 100
    single = P * (100 - d1 - d2) // 100
    t = f"Sebuah toko memberi diskon {d1}% untuk printer seharga {rp(P)}, lalu diskon tambahan {d2}% dari harga setelah diskon pertama. Harga yang harus dibayar adalah ………"
    ex = f"Setelah diskon {d1}%: {rp(P)} × {100 - d1}% = {rp(after1)}. Setelah diskon {d2}%: {rp(after1)} × {100 - d2}% = {rp(key)}. Diskon bertingkat tidak sama dengan diskon {d1 + d2}% sekaligus ({rp(single)})."
    return t, key, distract(rng, key, 4000, fmtf=rp, extra=[single, after1, P * d2 // 100]), ex, rp


def c_average(rng):
    while True:
        n = rng.choice([5, 6, 8, 9, 11]); m = rng.choice([70, 72, 75, 78, 80]); inc = rng.choice([1, 2, 3])
        key = (n + 1) * (m + inc) - n * m
        if key <= 98:
            break
    t = f"Rata-rata nilai ujian {n} orang peserta adalah {m}. Setelah nilai seorang peserta susulan ditambahkan, rata-ratanya menjadi {m + inc}. Nilai peserta susulan tersebut adalah ………"
    ex = f"Jumlah awal = {n} × {m} = {n * m}. Jumlah baru = {n + 1} × {m + inc} = {(n + 1) * (m + inc)}. Nilai peserta susulan = {(n + 1) * (m + inc)} − {n * m} = {key}."
    return t, key, distract(rng, key, 2, extra=[m + inc, m + inc * n]), ex, None


def c_ratio(rng):
    a, b, c = rng.choice([(2, 3, 5), (3, 4, 5), (1, 2, 3), (2, 5, 3), (4, 3, 2), (3, 5, 7)])
    unit = rng.choice([150_000, 200_000, 250_000, 300_000, 120_000])
    T = (a + b + c) * unit
    key = b * unit
    t = f"Dana hibah sebesar {rp(T)} dibagikan kepada tiga desa A, B, dan C dengan perbandingan {a} : {b} : {c}. Besar dana yang diterima desa B adalah ………"
    ex = f"Jumlah perbandingan = {a} + {b} + {c} = {a + b + c}. Bagian desa B = {b}/{a + b + c} × {rp(T)} = {rp(key)}."
    return t, key, distract(rng, key, unit // 2, fmtf=rp, extra=[a * unit, c * unit]), ex, rp


def c_profit(rng):
    buy = rng.choice([80_000, 120_000, 150_000, 200_000, 250_000, 60_000]); p = rng.choice([15, 20, 25, 30, 40])
    k = rng.choice([10, 12, 20, 25])
    key = buy * p // 100 * k
    t = f"Koperasi membeli {k} unit barang dengan harga {rp(buy)} per unit, lalu menjual semuanya dengan keuntungan {p}% per unit. Total keuntungan koperasi adalah ………"
    ex = f"Untung per unit = {p}% × {rp(buy)} = {rp(buy * p // 100)}. Total untung = {k} × {rp(buy * p // 100)} = {rp(key)}."
    return t, key, distract(rng, key, buy * p // 100, fmtf=rp, extra=[buy * p // 100 * (k - 1), buy * (100 + p) // 100 * k]), ex, rp


def c_workers(rng):
    k, d, d2 = rng.choice([(12, 20, 15), (15, 24, 18), (10, 30, 20), (18, 20, 15), (20, 18, 12), (16, 15, 12), (24, 10, 8)])
    need = k * d // d2
    key = need - k
    t = f"Sebuah proyek renovasi kantor dapat diselesaikan oleh {k} pekerja dalam {d} hari. Agar proyek selesai dalam {d2} hari, diperlukan tambahan pekerja sebanyak ……… orang."
    ex = f"Total pekerjaan = {k} × {d} = {k * d} hari-orang. Untuk {d2} hari dibutuhkan {k * d} : {d2} = {need} pekerja. Tambahan = {need} − {k} = {key} orang."
    return t, key, [f"{x} orang" for x in distract(rng, key, 1, extra=[need, d - d2])], ex, lambda v: f"{v} orang"


def c_age(rng):
    from math import gcd
    while True:
        x = rng.randint(6, 20); y = x + rng.randint(18, 32); n = rng.choice([4, 5, 6, 8, 10])
        g1 = gcd(x, y); g2 = gcd(x + n, y + n)
        if g1 > 1 and g2 > 1 and (x // g1, y // g1) != (x + n) // g2:
            break
    t = (f"Perbandingan umur Rina dan ayahnya saat ini adalah {x // g1} : {y // g1}. {n} tahun yang akan datang perbandingan umur mereka menjadi "
         f"{(x + n) // g2} : {(y + n) // g2}. Umur Rina saat ini adalah ……… tahun.")
    ex = (f"Misalkan umur Rina = {x // g1}k dan ayah = {y // g1}k. Maka ({x // g1}k + {n}) : ({y // g1}k + {n}) = {(x + n) // g2} : {(y + n) // g2}. "
          f"Diperoleh k = {g1}, sehingga umur Rina = {x // g1} × {g1} = {x} tahun.")
    return t, x, [f"{v} tahun" for v in distract(rng, x, 2, extra=[x + n, y - x])], ex, lambda v: f"{v} tahun"


CERITA = [c_work, c_meet, c_discount, c_average, c_ratio, c_profit, c_workers, c_age]


# ------------------------------------------------------------------ deret
def seq_text(terms, missing=None):
    return ", ".join("…" if i == missing else fmt(t) for i, t in enumerate(terms))


def d_secondlevel(rng):
    s = rng.randint(2, 20); d = rng.randint(2, 6); e = rng.randint(1, 3)
    terms = [s]
    for i in range(6):
        terms.append(terms[-1] + d + e * i)
    key = terms[6]
    t = f"{seq_text(terms[:6])}, …\nBilangan berikutnya dari deret tersebut adalah ………"
    diffs = [terms[i + 1] - terms[i] for i in range(5)]
    ex = f"Selisih antarsuku: {', '.join(map(str, diffs))} (bertambah {e}). Selisih berikutnya {diffs[-1] + e}, sehingga {terms[5]} + {diffs[-1] + e} = {key}."
    return t, key, distract(rng, key, e, extra=[terms[5] + diffs[-1]]), ex


def d_interleave(rng):
    a = rng.randint(2, 15); b = rng.randint(30, 60); p = rng.randint(3, 7); q = rng.randint(2, 6)
    terms = []
    for i in range(8):
        terms.append(a + p * (i // 2) if i % 2 == 0 else b - q * (i // 2))
    key = terms[7]
    t = f"{seq_text(terms[:7])}, …\nBilangan berikutnya dari deret tersebut adalah ………"
    ex = f"Deret terdiri dari dua pola berselang-seling. Suku ganjil: {', '.join(map(str, terms[0::2]))} (bertambah {p}). Suku genap: {', '.join(map(str, terms[1::2][:3]))} (berkurang {q}). Suku berikutnya adalah suku genap: {terms[5]} − {q} = {key}."
    return t, key, distract(rng, key, 1, extra=[terms[6] + p, terms[5] + q]), ex


def d_affine(rng):
    s = rng.randint(1, 5); k = rng.choice([2, 3]); c = rng.choice([-1, 1, 2, 3]) if k == 2 else rng.choice([-1, 1, 2])
    terms = [s]
    for _ in range(5):
        terms.append(terms[-1] * k + c)
    key = terms[5]
    t = f"{seq_text(terms[:5])}, …\nBilangan berikutnya dari deret tersebut adalah ………"
    op = f"+ {c}" if c > 0 else f"− {-c}"
    ex = f"Setiap suku diperoleh dari suku sebelumnya dikali {k} lalu {op}. Jadi {fmt(terms[4])} × {k} {op} = {fmt(key)}."
    return t, key, distract(rng, key, abs(c) + 1, extra=[terms[4] * k, terms[4] * k - c]), ex


def d_fib(rng):
    a = rng.randint(1, 6); b = rng.randint(a + 1, 9)
    terms = [a, b]
    for _ in range(5):
        terms.append(terms[-1] + terms[-2])
    key = terms[6]
    t = f"{seq_text(terms[:6])}, …\nBilangan berikutnya dari deret tersebut adalah ………"
    ex = f"Setiap suku adalah jumlah dua suku sebelumnya. Jadi {terms[4]} + {terms[5]} = {key}."
    return t, key, distract(rng, key, 2, extra=[terms[5] + (terms[5] - terms[4]), terms[5] * 2]), ex


def d_square(rng):
    n0 = rng.randint(2, 6); c = rng.choice([-2, -1, 1, 2, 3]); cube = rng.random() < .3
    f = (lambda n: n ** 3 + c) if cube else (lambda n: n * n + c)
    terms = [f(n0 + i) for i in range(6)]
    key = terms[5]
    t = f"{seq_text(terms[:5])}, …\nBilangan berikutnya dari deret tersebut adalah ………"
    pw = "³" if cube else "²"
    op = f"+ {c}" if c > 0 else f"− {-c}"
    ex = f"Suku-suku deret berbentuk n{pw} {op} untuk n = {n0}, {n0 + 1}, {n0 + 2}, … Suku berikutnya: {n0 + 5}{pw} {op} = {fmt(key)}."
    return t, key, distract(rng, key, 2, extra=[f(n0 + 5) - 2 * c, f(n0 + 6)]), ex


def d_altops(rng):
    s = rng.randint(2, 6); m = rng.choice([2, 3]); a = rng.randint(2, 7)
    terms = [s]
    for i in range(6):
        terms.append(terms[-1] * m if i % 2 == 0 else terms[-1] + a)
    key = terms[6]
    t = f"{seq_text(terms[:6])}, …\nBilangan berikutnya dari deret tersebut adalah ………"
    ex = f"Pola operasinya berselang-seling: × {m}, + {a}, × {m}, + {a}, … Operasi berikutnya adalah + {a}, sehingga {fmt(terms[5])} + {a} = {fmt(key)}."
    return t, key, distract(rng, key, a, extra=[terms[5] * m]), ex


def d_missing(rng):
    s = rng.randint(3, 30); d = rng.randint(3, 9); e = rng.choice([2, 3, 4])
    terms = [s]
    for i in range(6):
        terms.append(terms[-1] + d + e * i)
    miss = 3
    key = terms[miss]
    t = f"{seq_text(terms[:7], missing=miss)}\nBilangan yang tepat untuk mengisi titik-titik adalah ………"
    diffs = [terms[i + 1] - terms[i] for i in range(6)]
    ex = f"Selisih antarsuku bertambah {e}: {', '.join(map(str, diffs))}. Jadi suku yang hilang = {terms[2]} + {diffs[2]} = {key}."
    return t, key, distract(rng, key, 2, extra=[(terms[2] + terms[4]) // 2 if (terms[2] + terms[4]) // 2 != key else key + 1]), ex


DERET = [d_secondlevel, d_interleave, d_affine, d_fib, d_square, d_altops, d_missing]


# ------------------------------------------------------------------ perbandingan kuantitatif
PK_OPTS = ["P > Q", "P < Q", "P = Q", "P = 2Q", "Hubungan P dan Q tidak dapat ditentukan"]


def rel(P, Q):
    return "P = 2Q" if P == 2 * Q and P != Q else ("P = Q" if P == Q else ("P > Q" if P > Q else "P < Q"))


def k_values(rng):
    while True:
        a = rng.choice([12.5, 15, 20, 25, 35, 40, 60]); b = rng.choice([160, 240, 320, 360, 480, 560])
        p, q = rng.choice([(2, 3), (3, 4), (3, 8), (5, 6), (4, 5)]); e = q * rng.randint(10, 60)
        P = Fraction(a).limit_denominator(10) * b / 100; Q = Fraction(p, q) * e
        if P.denominator == 1 and Q.denominator == 1:
            break
    t = f"P = {fmt(a) if a != 12.5 else '12,5'}% dari {fmt(b)}\nQ = {p}/{q} dari {fmt(e)}\n\nHubungan yang tepat antara P dan Q adalah ………"
    ex = f"P = {fmt(a) if a != 12.5 else '12,5'}% × {fmt(b)} = {fmt(P)} dan Q = {p}/{q} × {fmt(e)} = {fmt(Q)}, sehingga {rel(P, Q)}."
    return t, rel(P, Q), ex


def k_quadratic(rng):
    r1, r2 = rng.sample(range(1, 9), 2)
    mode = rng.choice(["between", "above", "below"])
    lo, hi = min(r1, r2), max(r1, r2)
    if mode == "between" and hi - lo >= 2:
        y = rng.randint(lo + 1, hi - 1)
    elif mode == "below":
        y = lo - rng.randint(1, 3)
    else:
        y = hi + rng.randint(1, 3)
    s, p = r1 + r2, r1 * r2
    t = f"x adalah bilangan yang memenuhi x² − {s}x + {p} = 0\ny = {fmt(y)}\n\nHubungan yang tepat antara x (sebagai P) dan y (sebagai Q) adalah ………"
    if lo < y < hi:
        key = PK_OPTS[4]; ex = f"x² − {s}x + {p} = (x − {lo})(x − {hi}) = 0, sehingga x = {lo} atau x = {hi}. Karena y = {fmt(y)} berada di antara keduanya, x bisa lebih kecil atau lebih besar dari y. Hubungan tidak dapat ditentukan."
    elif y < lo:
        key = "P = 2Q" if y > 0 and lo == 2 * y and hi == 2 * y else "P > Q"
        ex = f"x² − {s}x + {p} = (x − {lo})(x − {hi}) = 0, sehingga x = {lo} atau x = {hi}. Keduanya lebih besar dari y = {fmt(y)}, jadi P > Q."
    else:
        key = "P < Q"
        ex = f"x² − {s}x + {p} = (x − {lo})(x − {hi}) = 0, sehingga x = {lo} atau x = {hi}. Keduanya lebih kecil dari y = {fmt(y)}, jadi P < Q."
    return t, key, ex


def k_meanmedian(rng):
    while True:
        data = sorted(rng.sample(range(2, 20), 5))
        mean = Fraction(sum(data), 5); med = data[2]
        if mean.denominator == 1:
            break
    show = data[:]; rng.shuffle(show)
    t = f"Data: {', '.join(map(str, show))}\nP = rata-rata data\nQ = median data\n\nHubungan yang tepat antara P dan Q adalah ………"
    ex = f"Data terurut: {', '.join(map(str, data))}. Rata-rata P = {sum(data)} : 5 = {fmt(mean)}; median Q = {med}. Jadi {rel(mean, med)}."
    return t, rel(mean, med), ex


def k_unit(rng):
    a_qty, b_qty = rng.choice([(3, 5), (4, 6), (2, 5), (6, 8)])
    pa = rng.choice([11_000, 12_000, 12_500, 13_000, 14_000]); pb = pa + rng.choice([-500, 0, 500, 1000])
    P, Q = pa, pb
    t = (f"Toko X menjual {a_qty} kg gula seharga {rp(pa * a_qty)}, sedangkan toko Y menjual {b_qty} kg gula yang sama seharga {rp(pb * b_qty)}.\n"
         f"P = harga per kg di toko X\nQ = harga per kg di toko Y\n\nHubungan yang tepat antara P dan Q adalah ………")
    ex = f"P = {rp(pa * a_qty)} : {a_qty} = {rp(pa)}; Q = {rp(pb * b_qty)} : {b_qty} = {rp(pb)}. Jadi {rel(P, Q)}."
    return t, rel(P, Q), ex


KUANT = [k_values, k_quadratic, k_meanmedian, k_unit]


SEEN = set()


def uniq(rng, f):
    for _ in range(50):
        r = f(rng)
        if r[0] not in SEEN:
            SEEN.add(r[0])
            return r
    raise RuntimeError("tidak bisa membuat soal unik: " + f.__name__)


def generate(pkg):
    rng = random.Random(7400 + pkg * 13)
    out = []
    diffs = ["mudah", "sedang", "sedang", "sulit"]
    for i, f in enumerate(rng.sample(BERHITUNG, 4)):
        t, key, ds, ex = uniq(rng, f)
        out.append(dict(sub="Berhitung", diff=diffs[i], text=t, correct=fmt(key), wrong=ds, ex=ex))
    for i, f in enumerate(rng.sample(CERITA, 4)):
        t, key, ds, ex, kf = uniq(rng, f)
        kt = key if isinstance(key, str) else (kf(key) if kf else fmt(key))
        out.append(dict(sub="Soal Cerita", diff=diffs[i], text=t, correct=kt, wrong=ds, ex=ex))
    for i, f in enumerate(rng.sample(DERET, 4)):
        t, key, ds, ex = uniq(rng, f)
        out.append(dict(sub="Deret Angka", diff=diffs[i], text=t, correct=fmt(key), wrong=ds, ex=ex))
    for i, f in enumerate(rng.sample(KUANT, 3)):
        t, key, ex = uniq(rng, f)
        out.append(dict(sub="Perbandingan Kuantitatif", diff=["sedang", "sedang", "sulit"][i], text=t, fixed=PK_OPTS, key_text=key, ex=ex))
    for q in out:
        if "wrong" in q:
            assert len(q["wrong"]) == 4 and q["correct"] not in q["wrong"] and len(set(q["wrong"])) == 4, q
    return out


if __name__ == "__main__":
    for p in range(2, 11):
        for q in generate(p):
            print(p, q["sub"], "|", q["text"].replace("\n", " / ")[:150], "| KUNCI:", q.get("correct") or q.get("key_text"), "| salah:", q.get("wrong"))
            print("   ", q["ex"])
