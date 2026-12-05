import type { CompetencyItem, ExamResult, Subtest } from "./types";

const ORDER: Subtest[] = ["TWK", "TIU", "TKP", "SKB"];

export interface CompetencyAgg {
  subtest: Subtest;
  materi: string;
  score: number;
  max: number;
  percent: number;
  attempts: number;
}

/** Menggabungkan analisis kompetensi dari banyak hasil ujian. */
export function aggregateCompetency(results: Pick<ExamResult, "competency">[]): CompetencyAgg[] {
  const map = new Map<string, CompetencyAgg>();
  for (const r of results) {
    for (const c of (r.competency ?? []) as CompetencyItem[]) {
      const key = `${c.subtest}|${c.materi}`;
      const cur = map.get(key) ?? { subtest: c.subtest, materi: c.materi, score: 0, max: 0, percent: 0, attempts: 0 };
      cur.score += Number(c.score) || 0;
      cur.max += Number(c.max) || 0;
      cur.attempts += 1;
      map.set(key, cur);
    }
  }
  return [...map.values()]
    .map((c) => ({ ...c, percent: c.max > 0 ? Math.round((c.score / c.max) * 1000) / 10 : 0 }))
    .sort((a, b) => ORDER.indexOf(a.subtest) - ORDER.indexOf(b.subtest) || a.materi.localeCompare(b.materi));
}

export function strongestWeakest(items: CompetencyAgg[]) {
  const sorted = [...items].filter((i) => i.max > 0).sort((a, b) => b.percent - a.percent);
  return { strongest: sorted.slice(0, 3), weakest: sorted.slice(-3).reverse() };
}

const TIPS: Record<string, string> = {
  Nasionalisme: "Pelajari tujuan nasional dalam Pembukaan UUD 1945, identitas nasional, dan contoh sikap cinta tanah air.",
  Integritas: "Latih soal kasus gratifikasi, konflik kepentingan, dan nilai BerAKHLAK ASN.",
  "Bela Negara": "Ulangi nilai dasar bela negara (UU 23/2019), jenis ancaman, dan komponen pertahanan.",
  "Empat Konsensus Kebangsaan": "Kuatkan Pancasila, pasal-pasal UUD 1945, NKRI, dan Bhinneka Tunggal Ika.",
  "Bahasa Indonesia": "Latih kalimat efektif, EYD, kata baku, dan pemahaman bacaan.",
  "Kemampuan Verbal": "Perbanyak latihan silogisme, penalaran induktif, dan soal analitis berbasis syarat.",
  "Kemampuan Numerik": "Latih berhitung cepat, deret angka, perbandingan kuantitatif, dan soal cerita.",
  "Kemampuan Figural": "Biasakan mengenali pola rotasi, pencerminan, jumlah sisi, dan pola matriks gambar.",
  "Pelayanan Publik": "Pilih respons yang ramah, cepat, tanpa pamrih, dan mendorong perbaikan layanan.",
  "Jejaring Kerja": "Utamakan kolaborasi, komunikasi efektif, dan pelibatan berbagai pihak.",
  "Sosial Budaya": "Utamakan toleransi, adaptasi, dan penghargaan terhadap keberagaman.",
  "Adaptasi Teknologi Informasi dan Komunikasi": "Pilih respons yang mau belajar teknologi, aman, dan etis.",
  Profesionalisme: "Pilih respons yang akuntabel, berintegritas, dan berorientasi kinerja.",
  Antiradikalisme: "Pilih respons yang menolak kekerasan, tidak memaksakan kehendak, dan setia pada Pancasila.",
};

export function recommendations(items: CompetencyAgg[], limit = 3) {
  return [...items]
    .filter((i) => i.max > 0 && i.percent < 80)
    .sort((a, b) => a.percent - b.percent)
    .slice(0, limit)
    .map((i) => ({ ...i, tip: TIPS[i.materi] ?? "Perbanyak latihan pada materi ini dan pelajari pembahasannya." }));
}
