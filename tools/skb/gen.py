"""Soal SKB berhitung yang kuncinya dihitung program (4 pilihan, satu kunci).

Setiap fungsi template menerima rng dan mengembalikan
(teks, kunci_teks, [3 pengecoh], pembahasan, submateri).
"""
import math
import random
from fractions import Fraction


def fmt(x, dec=2):
    if isinstance(x, Fraction):
        x = float(x)
    if isinstance(x, float) and abs(x - round(x)) < 1e-9:
        x = int(round(x))
    if isinstance(x, int):
        s = f"{abs(x):,}".replace(",", ".")
        return ("−" if x < 0 else "") + s
    s = f"{abs(x):,.{dec}f}".rstrip("0").rstrip(".")
    s = s.replace(",", "_").replace(".", ",").replace("_", ".")
    return ("−" if x < 0 else "") + s


def rp(x):
    return "Rp" + fmt(int(round(x)))


def pct(x, dec=2):
    return fmt(round(x, dec), dec) + "%"


def wrongs(key_val, cands, f, n=3):
    out, seen = [], {f(key_val)}
    for c in cands:
        t = f(c)
        if t not in seen and (not isinstance(c, (int, float)) or c >= 0):
            seen.add(t); out.append(t)
        if len(out) == n:
            break
    k = 1
    while len(out) < n:
        c = key_val * (1 + 0.1 * k) if key_val else k
        t = f(c)
        if t not in seen:
            seen.add(t); out.append(t)
        k += 1
    return out


# ====================================================================== STATISTISI
def st_mean(r):
    data = sorted(r.sample(range(10, 60), 7))
    while sum(data) % 7:
        data[-1] += 1
    m = sum(data) // 7
    sh = data[:]; r.shuffle(sh)
    return (f"Nilai tujuh responden: {', '.join(map(str, sh))}. Rata-rata hitung data tersebut adalah ………",
            fmt(m), wrongs(m, [data[3], m + 1, m - 2, (data[0] + data[-1]) / 2], fmt),
            f"Jumlah data = {sum(data)}, banyak data = 7, sehingga rata-rata = {sum(data)} : 7 = {m}.", "Ukuran pemusatan")


def st_median(r):
    n = r.choice([8, 10])
    data = sorted(r.sample(range(5, 80), n))
    med = Fraction(data[n // 2 - 1] + data[n // 2], 2)
    sh = data[:]; r.shuffle(sh)
    return (f"Diketahui data: {', '.join(map(str, sh))}. Median data tersebut adalah ………",
            fmt(med), wrongs(med, [data[n // 2 - 1], data[n // 2], Fraction(sum(data), n)], fmt),
            f"Data terurut: {', '.join(map(str, data))}. Karena banyak data genap ({n}), median = ({data[n // 2 - 1]} + {data[n // 2]}) : 2 = {fmt(med)}.", "Ukuran pemusatan")


def st_grouped_mean(r):
    lo = r.choice([10, 20, 30, 40])
    mids = [lo + 10 * i + 4.5 for i in range(4)]
    f = [r.randint(2, 9) for _ in range(4)]
    tot = sum(fi * mi for fi, mi in zip(f, mids))
    n = sum(f)
    m = Fraction(tot).limit_denominator(1000) / n
    rows = "; ".join(f"{int(mi - 4.5)}–{int(mi + 4.5)}: {fi}" for mi, fi in zip(mids, f))
    return (f"Data berkelompok (kelas: frekuensi) berikut: {rows}. Rata-rata data tersebut (menggunakan titik tengah kelas) adalah ………",
            fmt(round(float(m), 2)), wrongs(round(float(m), 2), [round(sum(mids) / 4, 2), round(float(m) + 1.5, 2), round(float(m) - 2.25, 2)], lambda v: fmt(round(v, 2))),
            f"Titik tengah kelas: {', '.join(fmt(x) for x in mids)}. Σf·x = {fmt(tot)}, Σf = {n}, rata-rata = {tot} : {n} ≈ {fmt(round(float(m), 2))}.", "Ukuran pemusatan")


def st_variance(r):
    m = r.randint(5, 20)
    devs = r.choice([[-3, -1, 0, 1, 3], [-4, -2, 0, 2, 4], [-2, -2, 0, 2, 2], [-5, -1, 0, 1, 5], [-6, -2, 0, 3, 5]])
    data = [m + d for d in devs]
    var = Fraction(sum(d * d for d in devs), 5)
    sh = data[:]; r.shuffle(sh)
    return (f"Data populasi: {', '.join(map(str, sh))}. Ragam (varians) populasi data tersebut adalah ………",
            fmt(var), wrongs(var, [Fraction(sum(d * d for d in devs), 4), Fraction(sum(abs(d) for d in devs), 5), var * 2], fmt),
            f"Rata-rata = {m}. Jumlah kuadrat simpangan = {sum(d * d for d in devs)}. Ragam populasi = {sum(d * d for d in devs)} : 5 = {fmt(var)} (dibagi N, bukan N − 1).", "Ukuran penyebaran")


def st_range_iqr(r):
    data = sorted(r.sample(range(10, 99), 11))
    q1, q3 = data[2], data[8]
    sh = data[:]; r.shuffle(sh)
    return (f"Diketahui 11 data: {', '.join(map(str, sh))}. Jika Q1 adalah data ke-3 dan Q3 data ke-9 setelah diurutkan, jangkauan antarkuartil adalah ………",
            fmt(q3 - q1), wrongs(q3 - q1, [data[-1] - data[0], (q3 - q1) / 2, data[7] - data[3]], fmt),
            f"Data terurut: {', '.join(map(str, data))}. Q1 = {q1}, Q3 = {q3}, jangkauan antarkuartil = {q3} − {q1} = {q3 - q1}.", "Kuartil & persentil")


def st_cv(r):
    m = r.choice([40, 50, 60, 80, 120, 150]); s = r.choice([4, 6, 9, 12, 15])
    cv = s / m * 100
    return (f"Upah harian buruh di suatu kabupaten memiliki rata-rata Rp{m}.000 dengan simpangan baku Rp{s}.000. Koefisien variasinya adalah ………",
            pct(cv), wrongs(cv, [m / s, cv * 2, cv / 2], pct),
            f"Koefisien variasi = simpangan baku : rata-rata × 100% = {s} : {m} × 100% = {pct(cv)}.", "Ukuran penyebaran")


def st_combined_mean(r):
    n1, n2 = r.choice([(20, 30), (25, 15), (40, 10), (30, 20)])
    m1, m2 = r.randint(60, 80), r.randint(70, 90)
    tot = n1 * m1 + n2 * m2
    m = Fraction(tot, n1 + n2)
    return (f"Rata-rata nilai {n1} pegawai kantor A adalah {m1}, sedangkan rata-rata {n2} pegawai kantor B adalah {m2}. Rata-rata gabungan kedua kantor adalah ………",
            fmt(round(float(m), 2)), wrongs(round(float(m), 2), [Fraction(m1 + m2, 2), round(float(m)) + 1, round(float(m), 2) - 1.5], lambda v: fmt(round(float(v), 2))),
            f"Rata-rata gabungan = ({n1}×{m1} + {n2}×{m2}) : ({n1}+{n2}) = {tot} : {n1 + n2} ≈ {fmt(round(float(m), 2))}. Rata-rata gabungan bukan sekadar rata-rata dari dua rata-rata.", "Ukuran pemusatan")


def st_comb(r):
    n, k = r.choice([(8, 3), (10, 4), (9, 2), (12, 3), (7, 3), (10, 3)])
    c = math.comb(n, k)
    return (f"Dari {n} orang pencacah akan dipilih {k} orang untuk tim pengawas lapangan. Banyak cara memilih tim tersebut adalah ………",
            fmt(c), wrongs(c, [math.perm(n, k), c * 2, n * k], fmt),
            f"Urutan tidak diperhatikan, gunakan kombinasi: C({n},{k}) = {n}! : ({k}!·{n - k}!) = {c}.", "Kaidah pencacahan & peluang")


def st_perm(r):
    n, k = r.choice([(6, 3), (7, 2), (8, 3), (5, 3), (9, 2)])
    p = math.perm(n, k)
    return (f"Dari {n} kandidat akan dipilih ketua, sekretaris{', dan bendahara' if k == 3 else ''} panitia survei (tidak boleh rangkap). Banyak susunan yang mungkin adalah ………",
            fmt(p), wrongs(p, [math.comb(n, k), n ** k, p // 2], fmt),
            f"Jabatan berbeda berarti urutan diperhatikan, gunakan permutasi: P({n},{k}) = {n}! : {n - k}! = {p}.", "Kaidah pencacahan & peluang")


def st_prob_ball(r):
    a, b = r.randint(3, 8), r.randint(2, 7)
    n = a + b
    p = Fraction(a * (a - 1), n * (n - 1))
    return (f"Sebuah kotak berisi {a} kuesioner lengkap dan {b} kuesioner tidak lengkap. Diambil 2 kuesioner sekaligus secara acak. Peluang keduanya lengkap adalah ………",
            f"{p.numerator}/{p.denominator}", [f"{q.numerator}/{q.denominator}" for q in dict.fromkeys([Fraction(a * a, n * n), Fraction(a, n), Fraction(a * b, n * (n - 1))]) if q != p][:3] or ["1/2", "1/3", "1/4"],
            f"Peluang = C({a},2) : C({n},2) = {math.comb(a, 2)} : {math.comb(n, 2)} = {p.numerator}/{p.denominator}.", "Kaidah pencacahan & peluang")


def st_binom(r):
    n = r.choice([3, 4]); k = r.choice([1, 2]); p = r.choice([Fraction(1, 2), Fraction(1, 5), Fraction(2, 5), Fraction(1, 4)])
    val = math.comb(n, k) * p ** k * (1 - p) ** (n - k)
    f = lambda q: f"{q.numerator}/{q.denominator}"
    cands = [c for c in [p ** k * (1 - p) ** (n - k), math.comb(n, k) * p ** k, val * 2, val / 2, p ** k, 1 - val] if 0 < c < 1 and c != val]
    return (f"Peluang seorang responden menolak diwawancarai adalah {f(p)}. Jika dikunjungi {n} responden secara independen, peluang tepat {k} responden menolak adalah ………",
            f(val), [f(c) for c in dict.fromkeys(cands) if c != val][:3],
            f"Distribusi binomial: C({n},{k})·({f(p)})^{k}·({f(1 - p)})^{n - k} = {math.comb(n, k)} × {f(p ** k)} × {f((1 - p) ** (n - k))} = {f(val)}.", "Distribusi binomial")


def st_expect(r):
    xs = [0, 1, 2, 3]
    ps = r.choice([[Fraction(1, 10), Fraction(3, 10), Fraction(4, 10), Fraction(2, 10)], [Fraction(2, 10), Fraction(2, 10), Fraction(5, 10), Fraction(1, 10)], [Fraction(1, 4), Fraction(1, 4), Fraction(1, 4), Fraction(1, 4)], [Fraction(3, 10), Fraction(4, 10), Fraction(2, 10), Fraction(1, 10)]])
    e = sum(x * p for x, p in zip(xs, ps))
    tbl = ", ".join(f"P(X={x}) = {fmt(float(p))}" for x, p in zip(xs, ps))
    return (f"Banyak anggota rumah tangga yang bekerja (X) memiliki distribusi: {tbl}. Nilai harapan E(X) adalah ………",
            fmt(float(e)), wrongs(float(e), [1.5, float(e) + 0.5, float(e) - 0.3], lambda v: fmt(round(v, 2))),
            f"E(X) = Σ x·P(X=x) = {' + '.join(f'{x}×{fmt(float(p))}' for x, p in zip(xs, ps))} = {fmt(float(e))}.", "Nilai harapan")


def st_z(r):
    m = r.choice([60, 65, 70, 75]); s = r.choice([5, 8, 10, 4]); k = r.choice([1, 1.5, 2, -1, -0.5])
    x = m + k * s
    return (f"Nilai ujian berdistribusi normal dengan rata-rata {m} dan simpangan baku {s}. Angka baku (skor z) untuk nilai {fmt(x)} adalah ………",
            fmt(k), wrongs(k, [x / s, (x - m), -k], fmt),
            f"z = (x − μ) : σ = ({fmt(x)} − {m}) : {s} = {fmt(k)}.", "Distribusi normal & angka baku")


def st_normal_prob(r):
    m = r.choice([50, 100, 200]); s = r.choice([10, 20, 5])
    x = m + s
    return (f"Pengeluaran per kapita berdistribusi normal dengan rata-rata {m} ribu dan simpangan baku {s} ribu. Jika P(Z < 1) = 0,8413, persentase penduduk dengan pengeluaran lebih dari {x} ribu adalah ………",
            "15,87%", ["84,13%", "34,13%", "68,26%"],
            f"z = ({x} − {m}) : {s} = 1. P(X > {x}) = P(Z > 1) = 1 − 0,8413 = 0,1587 = 15,87%.", "Distribusi normal & angka baku")


def st_ci(r):
    n = r.choice([100, 400, 64, 144]); s = r.choice([20, 40, 16, 24]); m = r.choice([150, 200, 250, 300])
    se = s / math.sqrt(n)
    lo, hi = m - 1.96 * se, m + 1.96 * se
    f = lambda a, b: f"{fmt(round(a, 2))} sampai {fmt(round(b, 2))}"
    return (f"Sampel acak {n} rumah tangga memiliki rata-rata pengeluaran {m} ribu rupiah dengan simpangan baku {s} ribu. Selang kepercayaan 95% (z = 1,96) bagi rata-rata populasi adalah ………",
            f(lo, hi), [f(m - 1.96 * s, m + 1.96 * s), f(m - 1.645 * se, m + 1.645 * se), f(m - se, m + se)],
            f"Galat baku = {s} : √{n} = {fmt(round(se, 2))}. Selang = {m} ± 1,96 × {fmt(round(se, 2))} = {f(lo, hi)}.", "Estimasi & selang kepercayaan")


def st_regression(r):
    b = r.choice([2, 3, 0.5, 1.5, 4]); a = r.choice([10, 20, 5, 12])
    x = r.choice([10, 20, 15, 8])
    y = a + b * x
    return (f"Persamaan regresi pengeluaran (Y) terhadap pendapatan (X) adalah Y = {fmt(a)} + {fmt(b)}X. Perkiraan Y ketika X = {x} adalah ………",
            fmt(y), wrongs(y, [b * x, a * x + b, a + x], fmt),
            f"Substitusi X = {x}: Y = {fmt(a)} + {fmt(b)} × {x} = {fmt(y)}.", "Korelasi & regresi")


def st_slope(r):
    xs = [1, 2, 3, 4, 5]
    b = r.choice([2, 3, 4]); a = r.choice([1, 2, 5])
    noise = r.choice([[0, 1, -1, 0, 0], [1, -1, 0, 0, 0], [0, 0, 0, 0, 0]])
    ys = [a + b * x + e for x, e in zip(xs, noise)]
    mx, my = 3, Fraction(sum(ys), 5)
    sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys)); sxx = sum((x - mx) ** 2 for x in xs)
    slope = Fraction(sxy) / sxx
    return (f"Data X: 1, 2, 3, 4, 5 dan Y: {', '.join(map(str, ys))}. Koefisien kemiringan (b) garis regresi kuadrat terkecil Y atas X adalah ………",
            fmt(round(float(slope), 2)), wrongs(round(float(slope), 2), [float(my) / 3, round(float(slope), 2) + 1, float(sxy)], lambda v: fmt(round(float(v), 2))),
            f"b = Σ(x−x̄)(y−ȳ) : Σ(x−x̄)² = {fmt(float(sxy))} : {sxx} = {fmt(round(float(slope), 2))}.", "Korelasi & regresi")


def st_infl(r):
    i0 = r.choice([110.25, 112.40, 105.80, 118.50, 120.00]); g = r.choice([0.02, 0.025, 0.031, 0.015, 0.04])
    i1 = round(i0 * (1 + g), 2)
    inf = (i1 - i0) / i0 * 100
    return (f"IHK suatu kota bulan Desember tahun lalu sebesar {fmt(i0)} dan Desember tahun ini {fmt(i1)}. Inflasi tahun kalender (year-to-date Desember) kota tersebut adalah ………",
            pct(inf), wrongs(inf, [i1 - i0, (i1 - i0) / i1 * 100, inf * 1.5], pct),
            f"Inflasi = (IHK akhir − IHK awal) : IHK awal × 100% = ({fmt(i1)} − {fmt(i0)}) : {fmt(i0)} × 100% = {pct(inf)}.", "Inflasi & IHK")


def st_growth(r):
    p0 = r.choice([120, 150, 200, 240, 80]); g = r.choice([0.04, 0.05, 0.051, 0.045, 0.06])
    p1 = round(p0 * (1 + g), 1)
    gr = (p1 - p0) / p0 * 100
    return (f"PDRB atas dasar harga konstan suatu provinsi tahun 2024 sebesar Rp{fmt(p0)} triliun dan tahun 2025 sebesar Rp{fmt(p1)} triliun. Laju pertumbuhan ekonomi tahun 2025 adalah ………",
            pct(gr), wrongs(gr, [p1 - p0, (p1 - p0) / p1 * 100, gr + 1], pct),
            f"Pertumbuhan ekonomi dihitung dari PDRB harga konstan: ({fmt(p1)} − {fmt(p0)}) : {fmt(p0)} × 100% = {pct(gr)}.", "PDB/PDRB & pertumbuhan ekonomi")


def st_tpt(r):
    ak = r.choice([500, 640, 800, 1200, 950]) * 1000; u = r.choice([0.04, 0.05, 0.062, 0.035, 0.07])
    pg = int(ak * u)
    tpt = pg / ak * 100
    puk = round(ak / r.choice([0.68, 0.7, 0.65]), -3)
    return (f"Di suatu kabupaten terdapat {fmt(puk)} penduduk usia kerja, {fmt(ak)} angkatan kerja, dan {fmt(pg)} pengangguran. Tingkat Pengangguran Terbuka (TPT) adalah ………",
            pct(tpt), wrongs(tpt, [pg / puk * 100, ak / puk * 100, tpt * 2], pct),
            f"TPT = pengangguran : angkatan kerja × 100% = {fmt(pg)} : {fmt(ak)} × 100% = {pct(tpt)}.", "Ketenagakerjaan")


def st_tpak(r):
    puk = r.choice([800, 1000, 1250, 640]) * 1000; t = r.choice([0.66, 0.68, 0.7, 0.72])
    ak = int(puk * t)
    val = ak / puk * 100
    return (f"Penduduk usia kerja suatu provinsi berjumlah {fmt(puk)} orang dan angkatan kerjanya {fmt(ak)} orang. Tingkat Partisipasi Angkatan Kerja (TPAK) adalah ………",
            pct(val), wrongs(val, [100 - val, puk / ak * 100, val / 2], pct),
            f"TPAK = angkatan kerja : penduduk usia kerja × 100% = {fmt(ak)} : {fmt(puk)} × 100% = {pct(val)}.", "Ketenagakerjaan")


def st_dependency(r):
    young = r.choice([250, 300, 280]) * 1000; old = r.choice([60, 80, 90]) * 1000; prod = r.choice([700, 750, 800]) * 1000
    val = (young + old) / prod * 100
    return (f"Suatu daerah memiliki {fmt(young)} penduduk usia 0–14 tahun, {fmt(prod)} penduduk usia 15–64 tahun, dan {fmt(old)} penduduk usia 65 tahun ke atas. Rasio ketergantungan totalnya adalah ………",
            fmt(round(val, 2)), wrongs(round(val, 2), [young / prod * 100, prod / (young + old) * 100, old / prod * 100], lambda v: fmt(round(v, 2))),
            f"Rasio ketergantungan = (penduduk 0–14 + 65+) : penduduk 15–64 × 100 = {fmt(young + old)} : {fmt(prod)} × 100 = {fmt(round(val, 2))}.", "Kemiskinan & IPM")


def st_sample_size(r):
    N = r.choice([1000, 2000, 500, 4000]); e = r.choice([0.05, 0.1])
    n = N / (1 + N * e * e)
    return (f"Populasi rumah tangga sebanyak {fmt(N)}. Dengan rumus Slovin dan batas kesalahan {pct(e * 100, 0)}, ukuran sampel minimal (dibulatkan ke atas) adalah ………",
            fmt(math.ceil(n)), wrongs(math.ceil(n), [math.ceil(N * e), math.ceil(N / (N * e * e)), math.ceil(n) + 50], fmt),
            f"Slovin: n = N : (1 + N·e²) = {fmt(N)} : (1 + {fmt(N)} × {fmt(e * e, 4)}) = {fmt(round(n, 2))} ≈ {math.ceil(n)}.", "Ukuran sampel")


def st_systematic(r):
    N = r.choice([1200, 1500, 900, 2400]); n = r.choice([60, 50, 30, 80])
    while N % n:
        n += 10
    k = N // n; s = r.randint(1, k)
    m = r.choice([3, 5, 10])
    val = s + (m - 1) * k
    return (f"Dari kerangka sampel {fmt(N)} rumah tangga akan diambil {n} sampel dengan sampling sistematik. Jika angka awal acak adalah {s}, nomor urut sampel ke-{m} adalah ………",
            fmt(val), wrongs(val, [s + m * k, m * k, s * m], fmt),
            f"Interval k = {fmt(N)} : {n} = {k}. Sampel ke-{m} = {s} + ({m} − 1) × {k} = {val}.", "Teknik sampling")


STATISTISI = {
    "Statistika Deskriptif": [st_mean, st_median, st_grouped_mean, st_variance, st_range_iqr, st_cv, st_combined_mean],
    "Peluang & Distribusi": [st_comb, st_perm, st_prob_ball, st_binom, st_expect, st_z, st_normal_prob],
    "Metode Sampling & Survei": [st_sample_size, st_systematic],
    "Statistika Inferensial": [st_ci, st_regression, st_slope],
    "Statistik Resmi & Indikator": [st_infl, st_growth, st_tpt, st_tpak, st_dependency],
}
STATISTISI_N = {"Statistika Deskriptif": 14, "Peluang & Distribusi": 10, "Metode Sampling & Survei": 3, "Statistika Inferensial": 6, "Statistik Resmi & Indikator": 7}


# ====================================================================== AKUNTANSI (APBN & AUDITOR)
def ak_straight(r):
    cost = r.choice([120, 240, 360, 480, 600, 150]) * 1_000_000; life = r.choice([4, 5, 8, 10]); yrs = r.randint(1, life - 1)
    dep = cost / life
    book = cost - dep * yrs
    return (f"Sebuah aset peralatan diperoleh dengan nilai {rp(cost)}, masa manfaat {life} tahun, tanpa nilai residu, disusutkan dengan metode garis lurus. Nilai buku aset setelah {yrs} tahun adalah ………",
            rp(book), wrongs(book, [cost - dep, dep * yrs, cost - cost / (life - 1) * yrs], rp),
            f"Penyusutan per tahun = {rp(cost)} : {life} = {rp(dep)}. Akumulasi {yrs} tahun = {rp(dep * yrs)}. Nilai buku = {rp(cost)} − {rp(dep * yrs)} = {rp(book)}.", "Penyusutan aset tetap")


def ak_partial_year(r):
    cost = r.choice([96, 144, 192, 240]) * 1_000_000; life = r.choice([4, 8]); months = r.choice([3, 6, 9])
    dep = cost / life * months / 12
    return (f"Kendaraan dinas senilai {rp(cost)} dengan masa manfaat {life} tahun mulai digunakan sehingga harus disusutkan selama {months} bulan pada tahun pertama (garis lurus, tanpa residu). Beban penyusutan tahun pertama adalah ………",
            rp(dep), wrongs(dep, [cost / life, cost / life / 2 if months != 6 else cost / life / 4, cost / life * (12 - months) / 12], rp),
            f"Penyusutan setahun = {rp(cost)} : {life} = {rp(cost / life)}. Untuk {months} bulan = {rp(cost / life)} × {months}/12 = {rp(dep)}.", "Penyusutan aset tetap")


def ak_persediaan(r):
    a = r.randint(10, 40) * 1_000_000; b = r.randint(20, 80) * 1_000_000; c = r.randint(5, 30) * 1_000_000
    val = a + b - c
    return (f"Persediaan ATK awal tahun {rp(a)}, pembelian selama tahun {rp(b)}, dan hasil inventarisasi fisik akhir tahun {rp(c)}. Beban persediaan pada Laporan Operasional adalah ………",
            rp(val), wrongs(val, [b, a + b, b - c], rp),
            f"Beban persediaan = persediaan awal + pembelian − persediaan akhir = {rp(a)} + {rp(b)} − {rp(c)} = {rp(val)}.", "Laporan Realisasi Anggaran & Laporan Operasional")


def ak_lra(r):
    pagu = r.choice([1200, 1500, 2000, 2400, 800]) * 1_000_000; p = r.choice([0.85, 0.9, 0.925, 0.78, 0.96])
    real = int(pagu * p)
    return (f"Pagu belanja barang suatu satker {rp(pagu)} dan realisasinya {rp(real)}. Persentase penyerapan anggaran belanja barang adalah ………",
            pct(p * 100), wrongs(p * 100, [(1 - p) * 100, pagu / real * 100, p * 100 - 5], pct),
            f"Penyerapan = realisasi : pagu × 100% = {rp(real)} : {rp(pagu)} × 100% = {pct(p * 100)}.", "Laporan Realisasi Anggaran & Laporan Operasional")


def ak_pph22(r):
    harga = r.choice([20, 35, 50, 75, 120]) * 1_000_000
    val = harga * 0.015
    return (f"Bendahara pengeluaran membeli barang dengan harga {rp(harga)} (belum termasuk PPN) dari penyedia ber-NPWP. PPh Pasal 22 yang dipungut sebesar 1,5% adalah ………",
            rp(val), wrongs(val, [harga * 0.02, harga * 0.11, harga * 0.03], rp),
            f"PPh 22 = 1,5% × {rp(harga)} = {rp(val)}.", "Pemotongan & pemungutan pajak")


def ak_pph23(r):
    bruto = r.choice([10, 15, 25, 40, 60]) * 1_000_000
    val = bruto * 0.02
    return (f"Satker membayar jasa pemeliharaan jaringan kepada badan usaha ber-NPWP sebesar {rp(bruto)} (jumlah bruto, tidak termasuk PPN). PPh Pasal 23 yang dipotong (2%) adalah ………",
            rp(val), wrongs(val, [bruto * 0.015, bruto * 0.04, bruto * 0.1], rp),
            f"PPh 23 atas jasa = 2% × jumlah bruto = 2% × {rp(bruto)} = {rp(val)}.", "Pemotongan & pemungutan pajak")


def ak_pph42(r):
    sewa = r.choice([24, 36, 60, 120]) * 1_000_000
    val = sewa * 0.1
    return (f"Satker menyewa gedung untuk gudang dengan nilai sewa {rp(sewa)}. PPh Pasal 4 ayat (2) atas sewa tanah dan/atau bangunan sebesar 10% yang dipotong adalah ………",
            rp(val), wrongs(val, [sewa * 0.02, sewa * 0.015, sewa * 0.11], rp),
            f"PPh final sewa tanah/bangunan = 10% × {rp(sewa)} = {rp(val)}.", "Pemotongan & pemungutan pajak")


def ak_net_ls(r):
    nilai = r.choice([30, 45, 60, 90]) * 1_000_000
    pph = nilai * 0.02
    net = nilai - pph
    return (f"Tagihan jasa konsultan sebesar {rp(nilai)} dibayar secara LS kepada pihak ketiga dengan pemotongan PPh 23 sebesar 2% (tanpa potongan lain). Jumlah bersih yang ditransfer kepada pihak ketiga adalah ………",
            rp(net), wrongs(net, [nilai, nilai - nilai * 0.1, nilai + pph], rp),
            f"Potongan PPh 23 = 2% × {rp(nilai)} = {rp(pph)}. Jumlah bersih = {rp(nilai)} − {rp(pph)} = {rp(net)}.", "Pembayaran LS")


def ak_akrual_pendapatan(r):
    total = r.choice([12, 24, 36]) * 10_000_000; months = 12; used = r.choice([3, 4, 6, 8])
    val = total * used / months
    return (f"Pada 1 {['Januari','Februari','Maret','April','Mei','Juni','Juli','Agustus','September','Oktober','November','Desember'][12 - used]} sebuah satker menerima pembayaran sewa ruang kantin untuk 12 bulan sebesar {rp(total)}. Pada 31 Desember, pendapatan sewa yang diakui dalam Laporan Operasional (basis akrual) adalah ………",
            rp(val), wrongs(val, [total, total - val, total / 12], rp),
            f"Pendapatan diakui sesuai periode yang telah dilalui ({used} bulan): {rp(total)} × {used}/12 = {rp(val)}. Sisanya dicatat sebagai pendapatan diterima di muka.", "SAP berbasis akrual")


def ak_beban_dibayar_dimuka(r):
    total = r.choice([12, 18, 24]) * 1_000_000; used = r.choice([2, 3, 5, 6])
    val = total * (12 - used) / 12
    return (f"Satker membayar premi asuransi gedung untuk 12 bulan sebesar {rp(total)}. Sampai tanggal neraca, manfaat yang sudah terpakai {used} bulan. Nilai beban dibayar di muka yang disajikan di neraca adalah ………",
            rp(val), wrongs(val, [total * used / 12, total, total / 12], rp),
            f"Sisa manfaat {12 - used} bulan: {rp(total)} × {12 - used}/12 = {rp(val)}.", "Jurnal & neraca")


def ak_equation(r):
    aset = r.choice([500, 750, 900, 1200]) * 1_000_000; kew = r.choice([100, 150, 200, 250]) * 1_000_000
    eq = aset - kew
    return (f"Neraca suatu entitas menunjukkan total aset {rp(aset)} dan total kewajiban {rp(kew)}. Besarnya ekuitas adalah ………",
            rp(eq), wrongs(eq, [aset + kew, kew, aset], rp),
            f"Persamaan dasar: aset = kewajiban + ekuitas, sehingga ekuitas = {rp(aset)} − {rp(kew)} = {rp(eq)}.", "Persamaan akuntansi & jurnal")


def ak_current_ratio(r):
    ca = r.choice([300, 450, 600, 800]) * 1_000_000; cl = r.choice([150, 200, 250, 400]) * 1_000_000
    val = ca / cl
    return (f"Sebuah BUMD memiliki aset lancar {rp(ca)} dan kewajiban lancar {rp(cl)}. Rasio lancar (current ratio) BUMD tersebut adalah ………",
            fmt(round(val, 2)) + " kali", [fmt(round(x, 2)) + " kali" for x in dict.fromkeys([cl / ca, val + 0.5, val * 2]) if round(x, 2) != round(val, 2)][:3],
            f"Rasio lancar = aset lancar : kewajiban lancar = {rp(ca)} : {rp(cl)} = {fmt(round(val, 2))} kali.", "Rasio keuangan")


def ak_der(r):
    debt = r.choice([200, 300, 450, 600]) * 1_000_000; eq = r.choice([400, 500, 600, 900]) * 1_000_000
    val = debt / eq
    return (f"Total utang sebuah BUMD {rp(debt)} dan total ekuitasnya {rp(eq)}. Rasio utang terhadap ekuitas (debt to equity ratio) adalah ………",
            fmt(round(val, 2)), wrongs(round(val, 2), [eq / debt, debt / (debt + eq), val + 1], lambda v: fmt(round(v, 2))),
            f"DER = total utang : total ekuitas = {rp(debt)} : {rp(eq)} = {fmt(round(val, 2))}.", "Rasio keuangan")


def ak_materiality(r):
    base = r.choice([20, 25, 40, 50, 80]) * 1_000_000_000; p = r.choice([0.005, 0.01, 0.02])
    val = base * p
    return (f"Auditor menetapkan materialitas awal sebesar {pct(p * 100)} dari total belanja {rp(base)}. Nilai materialitas awal tersebut adalah ………",
            rp(val), wrongs(val, [base * p * 10, base * p / 2, base * (p + 0.01)], rp),
            f"Materialitas = {pct(p * 100)} × {rp(base)} = {rp(val)}.", "Sampling audit & materialitas")


def ak_sampling_interval(r):
    pop = r.choice([2, 3, 4, 6]) * 1_000_000_000; n = r.choice([40, 50, 60, 80])
    val = pop / n
    return (f"Dalam sampling unit moneter, nilai populasi tagihan {rp(pop)} dan ukuran sampel {n}. Interval sampling yang digunakan adalah ………",
            rp(val), wrongs(val, [pop / (n * 2), pop / n * 2, pop * n / 1000], rp),
            f"Interval sampling = nilai populasi : ukuran sampel = {rp(pop)} : {n} = {rp(val)}.", "Sampling audit & materialitas")


def ak_markup(r):
    q = r.choice([20, 40, 50, 100]); hp = r.choice([3, 4.5, 6, 12]) * 1_000_000; mk = r.choice([0.2, 0.25, 0.3, 0.4])
    hk = hp * (1 + mk)
    loss = (hk - hp) * q
    return (f"Dalam audit investigatif ditemukan {q} unit laptop dibeli dengan harga {rp(hk)} per unit, padahal harga wajar yang dapat dipertanggungjawabkan {rp(hp)} per unit. Indikasi kemahalan harga total adalah ………",
            rp(loss), wrongs(loss, [hk * q, (hk - hp), hp * q * mk / 2], rp),
            f"Selisih per unit = {rp(hk)} − {rp(hp)} = {rp(hk - hp)}. Total = {q} × {rp(hk - hp)} = {rp(loss)}.", "Penghitungan kerugian negara")


def ak_gross_margin(r):
    sales = r.choice([500, 800, 1200]) * 1_000_000; cogs_p = r.choice([0.6, 0.65, 0.7, 0.75])
    cogs = sales * cogs_p
    gm = (sales - cogs) / sales * 100
    return (f"Pendapatan usaha BLUD sebesar {rp(sales)} dan harga pokok penjualannya {rp(cogs)}. Margin laba kotor adalah ………",
            pct(gm), wrongs(gm, [cogs_p * 100, (sales - cogs) / cogs * 100, gm / 2], pct),
            f"Margin laba kotor = (pendapatan − HPP) : pendapatan × 100% = {rp(sales - cogs)} : {rp(sales)} × 100% = {pct(gm)}.", "Rasio keuangan")


APKAPBN = {
    "Pelaksanaan Anggaran": [ak_pph22, ak_pph23, ak_pph42, ak_net_ls],
    "Akuntansi & Pelaporan Keuangan": [ak_persediaan, ak_lra, ak_akrual_pendapatan, ak_beban_dibayar_dimuka, ak_equation],
    "Pengelolaan Barang Milik Negara": [ak_straight, ak_partial_year],
}
APKAPBN_N = {"Pelaksanaan Anggaran": 8, "Akuntansi & Pelaporan Keuangan": 10, "Pengelolaan Barang Milik Negara": 4}

AUDITOR = {
    "Akuntansi & Analisis Keuangan": [ak_straight, ak_equation, ak_current_ratio, ak_der, ak_gross_margin, ak_persediaan, ak_partial_year],
    "Teknik Audit, Bukti & Sampling": [ak_materiality, ak_sampling_interval],
    "Audit Kinerja, PBJ & Investigatif": [ak_markup],
}
AUDITOR_N = {"Akuntansi & Analisis Keuangan": 12, "Teknik Audit, Bukti & Sampling": 4, "Audit Kinerja, PBJ & Investigatif": 2}


# ====================================================================== PBJ & PERAWAT
def pbj_denda(r):
    nilai = r.choice([400, 600, 850, 1200]) * 1_000_000; hari = r.choice([5, 8, 10, 12])
    val = nilai * hari / 1000
    return (f"Nilai kontrak pengadaan barang {rp(nilai)} (sebelum PPN) dan penyedia terlambat {hari} hari kalender. Denda keterlambatan sebesar 1‰ (satu permil) per hari dari nilai kontrak adalah ………",
            rp(val), wrongs(val, [nilai * hari / 100, nilai / 1000, nilai * 0.05], rp),
            f"Denda = 1/1000 × {rp(nilai)} × {hari} hari = {rp(val)}.", "Serah terima & denda")


def pbj_hps(r):
    items = [(r.choice([10, 20, 25, 40]), r.choice([1.2, 2.5, 3.5, 7.5]) * 1_000_000) for _ in range(2)]
    sub = sum(q * h for q, h in items)
    margin = r.choice([0.1, 0.15])
    val = sub * (1 + margin)
    return (f"Untuk menyusun HPS jasa lainnya, Pejabat Pembuat Komitmen menghitung biaya langsung: {items[0][0]} unit × {rp(items[0][1])} dan {items[1][0]} unit × {rp(items[1][1])}, ditambah keuntungan dan biaya overhead {pct(margin * 100, 0)}. Nilai HPS sebelum PPN adalah ………",
            rp(val), wrongs(val, [sub, sub * (1 + margin + 0.11), sub * margin], rp),
            f"Biaya langsung = {rp(sub)}. Ditambah {pct(margin * 100, 0)} = {rp(sub)} × {fmt(1 + margin)} = {rp(val)}.", "Harga Perkiraan Sendiri")


def pbj_jaminan(r):
    nilai = r.choice([800, 1000, 1500, 2400]) * 1_000_000
    val = nilai * 0.05
    return (f"Nilai kontrak pekerjaan konstruksi {rp(nilai)} dan penawaran tidak lebih rendah dari 80% HPS. Jaminan pelaksanaan sebesar 5% dari nilai kontrak adalah ………",
            rp(val), wrongs(val, [nilai * 0.03, nilai * 0.1, nilai * 0.01], rp),
            f"Jaminan pelaksanaan = 5% × {rp(nilai)} = {rp(val)}.", "Jaminan")


PPBJ = {"Perencanaan & Persiapan Pengadaan": [pbj_hps], "Kontrak & Pelaksanaan Kontrak": [pbj_denda, pbj_jaminan]}
PPBJ_N = {"Perencanaan & Persiapan Pengadaan": 2, "Kontrak & Pelaksanaan Kontrak": 3}


def pr_tetes(r):
    vol = r.choice([500, 1000, 1500]); jam = r.choice([4, 6, 8, 12]); fd = r.choice([20, 15, 60])
    val = vol * fd / (jam * 60)
    return (f"Pasien mendapat instruksi infus NaCl 0,9% sebanyak {vol} ml dalam {jam} jam menggunakan set infus dengan faktor tetes {fd} tetes/ml. Kecepatan tetesan yang tepat adalah sekitar ………",
            f"{int(val + 0.5)} tetes/menit", [f"{int(x + 0.5)} tetes/menit" for x in dict.fromkeys([vol / jam, vol * fd / jam / 30, val * 2, val + 7, val / 2]) if int(x + 0.5) != int(val + 0.5)][:3],
            f"Tetes/menit = (volume × faktor tetes) : (waktu dalam menit) = ({vol} × {fd}) : ({jam} × 60) ≈ {int(val + 0.5)} tetes/menit.", "Pemberian obat & cairan")


def pr_dosis(r):
    bb = r.choice([10, 12, 15, 20]); dpk = r.choice([10, 15]); sedia = r.choice([(120, 5), (250, 5), (160, 5)])
    dosis = bb * dpk
    ml = dosis * sedia[1] / sedia[0]
    return (f"Anak dengan berat badan {bb} kg mendapat parasetamol {dpk} mg/kgBB per kali pemberian. Sediaan sirup {sedia[0]} mg/{sedia[1]} ml. Volume sirup sekali minum adalah ………",
            f"{fmt(round(ml + 1e-9, 1))} ml", [f"{fmt(round(x + 1e-9, 1))} ml" for x in dict.fromkeys([dosis / sedia[0], ml * 2, bb * sedia[1] / 10, ml + 2.5]) if round(x + 1e-9, 1) != round(ml + 1e-9, 1)][:3],
            f"Dosis = {bb} × {dpk} = {dosis} mg. Volume = {dosis} mg × {sedia[1]} ml : {sedia[0]} mg ≈ {fmt(round(ml + 1e-9, 1))} ml.", "Pemberian obat & cairan")


PERAWAT = {"Keperawatan Medikal Bedah": [pr_tetes, pr_dosis]}
PERAWAT_N = {"Keperawatan Medikal Bedah": 4}

REG = {"STATISTISI": (STATISTISI, STATISTISI_N), "APKAPBN": (APKAPBN, APKAPBN_N), "AUDITOR": (AUDITOR, AUDITOR_N),
       "PPBJ": (PPBJ, PPBJ_N), "PERAWAT": (PERAWAT, PERAWAT_N)}


def has(kode):
    return kode in REG


def generate(kode):
    if kode not in REG:
        return []
    tmpl, counts = REG[kode]
    rng = random.Random(f"skbgen-{kode}")
    out, seen = [], set()
    diffs = ["mudah", "sedang", "sedang", "sulit"]
    for materi, n in counts.items():
        fns = tmpl[materi]
        i = 0
        tries = 0
        while sum(1 for o in out if o["materi"] == materi) < n:
            tries += 1
            assert tries < 500, (kode, materi)
            f = fns[i % len(fns)]
            i += 1
            t, key, wr, ex, sub = f(rng)
            if t in seen or (f.__name__, key) in seen or key in wr or len(set(wr)) < 3:
                continue
            seen.add(t); seen.add((f.__name__, key))
            out.append({"materi": materi, "sub": sub, "diff": diffs[len(out) % 4], "text": t, "correct": key, "wrong": wr[:3], "ex": ex})
    return out


if __name__ == "__main__":
    for k in REG:
        for q in generate(k):
            print(k, "|", q["materi"], "|", q["text"][:140], "| KUNCI:", q["correct"], "| salah:", q["wrong"])
