import type { NeedType, PassingGrade, Subtest } from "./types";

export const NEED_LABELS: Record<NeedType, string> = {
  umum: "Umum",
  cum_laude: "Cum Laude",
  diaspora: "Diaspora",
  disabilitas: "Penyandang Disabilitas",
  papua: "Putra/Putri Papua",
  olahragawan: "Olahragawan Berprestasi",
};
export const NEED_TYPES = Object.keys(NEED_LABELS) as NeedType[];

export const SUBTEST_LABELS: Record<Subtest, string> = {
  TWK: "Tes Wawasan Kebangsaan",
  TIU: "Tes Intelegensia Umum",
  TKP: "Tes Karakteristik Pribadi",
  SKB: "Seleksi Kompetensi Bidang",
};

export const SUBTEST_COLORS: Record<Subtest, string> = {
  TWK: "#2563EB",
  TIU: "#142B4A",
  TKP: "#EAB54A",
  SKB: "#0F9D7A",
};

/** Kisi-kisi KepmenPANRB 674/2026 – dipakai sebagai pilihan materi & submateri. */
export const KISI_KISI: Record<Subtest, Record<string, string[]>> = {
  TWK: {
    Nasionalisme: ["Cinta tanah air", "Kesadaran berbangsa dan bernegara", "Penghargaan terhadap keberagaman",
      "Persatuan dan kesatuan", "Identitas nasional", "Cita-cita dan tujuan nasional", "Kepentingan nasional"],
    Integritas: ["Kejujuran", "Tanggung jawab", "Konsistensi", "Keteguhan moral",
      "Keselarasan pikiran, perkataan, sikap, dan tindakan", "Komitmen terhadap kepentingan negara"],
    "Bela Negara": ["Kecintaan kepada tanah air", "Kesadaran berbangsa dan bernegara", "Kesetiaan kepada Pancasila",
      "Kerelaan berkorban", "Kemampuan awal bela negara", "Kedaulatan, keutuhan wilayah, dan keselamatan bangsa",
      "Dasar hukum bela negara", "Nilai dasar bela negara", "Ancaman terhadap kedaulatan", "Bela negara di lingkungan kerja",
      "Menjaga keutuhan wilayah"],
    "Empat Konsensus Kebangsaan": ["Pancasila", "UUD NRI Tahun 1945", "NKRI", "Bhinneka Tunggal Ika"],
    "Bahasa Indonesia": ["Kedudukan bahasa Indonesia", "Penggunaan bahasa Indonesia", "Pemahaman informasi",
      "Kalimat efektif", "Ejaan", "Kata baku", "Evaluasi dan refleksi informasi"],
  },
  TIU: {
    "Kemampuan Verbal": ["Silogisme", "Penalaran Induktif", "Analitis"],
    "Kemampuan Numerik": ["Berhitung", "Deret Angka", "Perbandingan Kuantitatif", "Soal Cerita"],
    "Kemampuan Figural": ["Serial", "Analogi", "Penalaran Matriks"],
  },
  TKP: {
    "Pelayanan Publik": ["Orientasi pelayanan", "Respons cepat dan ramah", "Pelayanan tanpa pamrih",
      "Perbaikan kualitas layanan", "Pelayanan inklusif", "Efektivitas pelayanan"],
    "Jejaring Kerja": ["Kolaborasi internal", "Kolaborasi eksternal", "Memelihara hubungan kerja", "Komunikasi efektif",
      "Mendorong peran aktif berbagai pihak", "Kerja sama tim"],
    "Sosial Budaya": ["Hubungan sosial positif", "Menghargai keberagaman", "Toleransi", "Adaptasi sosial", "Komunitas harmonis"],
    "Adaptasi Teknologi Informasi dan Komunikasi": ["Penerimaan perubahan teknologi", "Pemanfaatan TIK secara bijak",
      "Peningkatan efektivitas tugas", "Etika dan keamanan TIK"],
    Profesionalisme: ["Keahlian sesuai bidang", "Akuntabilitas", "Integritas", "Komitmen kerja",
      "Kontribusi terhadap organisasi", "Pengembangan kompetensi"],
    Antiradikalisme: ["Berpikir dan bertindak bijak", "Menolak kekerasan", "Menolak pemaksaan kehendak",
      "Menerima perbedaan ideologi sesuai Pancasila"],
  },
  SKB: {},
};

const dateFmt = new Intl.DateTimeFormat("id-ID", { day: "numeric", month: "short", year: "numeric" });
const dateTimeFmt = new Intl.DateTimeFormat("id-ID", {
  day: "numeric", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit",
});

export const fmtDate = (d: string | Date | null | undefined) => (d ? dateFmt.format(new Date(d)) : "–");
export const fmtDateTime = (d: string | Date | null | undefined) => (d ? dateTimeFmt.format(new Date(d)) : "–");
export const fmtNum = (n: number | null | undefined, digits = 0) =>
  n === null || n === undefined || Number.isNaN(n) ? "–" : n.toLocaleString("id-ID", { maximumFractionDigits: digits });
export const pct = (v: number, max: number) => (max > 0 ? Math.round((v / max) * 1000) / 10 : 0);

export function fmtClock(ms: number) {
  const total = Math.max(0, Math.floor(ms / 1000));
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = total % 60;
  return [h, m, s].map((x) => String(x).padStart(2, "0")).join(":");
}

/** Evaluasi ambang batas di sisi klien – hanya untuk tabel perbandingan antarkategori. */
export function evaluateClient(g: PassingGrade, twk: number, tiu: number, tkp: number): boolean | null {
  const total = twk + tiu + tkp;
  if (g.rule === "per_subtest") return twk >= (g.twk_min ?? 0) && tiu >= (g.tiu_min ?? 0) && tkp >= (g.tkp_min ?? 0);
  if (g.rule === "total_and_tiu") return total >= (g.total_min ?? 0) && tiu >= (g.tiu_min ?? 0);
  return null;
}

export function passingSummary(g: PassingGrade): string {
  if (g.rule === "per_subtest") return `TWK ≥ ${g.twk_min}, TIU ≥ ${g.tiu_min}, TKP ≥ ${g.tkp_min}`;
  if (g.rule === "total_and_tiu") return `Total SKD ≥ ${g.total_min}, TIU ≥ ${g.tiu_min}`;
  return "Nilai terendah pelamar olahragawan berprestasi";
}
