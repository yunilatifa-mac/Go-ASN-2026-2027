// Target formasi & peta SKB (KepmenPANRB 674/2026 Lampiran I huruf G)

export interface SkbMateri {
  nama: string;
  porsi: number;
  topik: string[];
}

export interface SkbJabatan {
  kode: string;
  nama: string;
  kategori_code: string;
  pembina: string;
  jumlah_soal: 80 | 100;
  dominan_hitung: boolean;
  ringkasan: string | null;
  instansi_umum: string[];
  materi: SkbMateri[];
  tips: string[];
  urutan: number;
}

export interface StudentTarget {
  id: string;
  target_instansi: string | null;
  target_jabatan: string | null;
  target_formasi: string | null;
  target_updated_at: string | null;
  is_netra: boolean;
  is_kdkmp_knmp: boolean;
}

export const LAINNYA = "__LAINNYA__";

/** Saran nama instansi (peserta tetap boleh mengetik bebas). */
export const INSTANSI_SARAN = [
  "Badan Kepegawaian Negara",
  "Badan Pusat Statistik",
  "Badan Pengawasan Keuangan dan Pembangunan",
  "Arsip Nasional Republik Indonesia",
  "Lembaga Administrasi Negara",
  "Lembaga Kebijakan Pengadaan Barang/Jasa Pemerintah",
  "Kementerian Keuangan",
  "Kementerian Kesehatan",
  "Kementerian Pertanian",
  "Kementerian Hukum",
  "Kementerian Agama",
  "Kementerian Pendidikan Dasar dan Menengah",
  "Kementerian Dalam Negeri",
  "Kementerian Komunikasi dan Digital",
  "Kementerian Pendayagunaan Aparatur Negara dan Reformasi Birokrasi",
  "Kementerian Perhubungan",
  "Kementerian Pekerjaan Umum",
  "Kementerian Sosial",
  "Kementerian Lingkungan Hidup",
  "Kejaksaan Republik Indonesia",
  "Mahkamah Agung",
  "Pemerintah Provinsi …",
  "Pemerintah Kabupaten …",
  "Pemerintah Kota …",
];

/** Contoh formasi yang ditampilkan sebagai petunjuk pengisian. */
export const FORMASI_CONTOH = "Contoh: Ahli Pertama – Dinas Kominfo Kabupaten Sleman (kebutuhan umum)";

export type Prioritas = "utama" | "perkuat" | "pertahankan" | "tinggi" | "sedang";

export const PRIORITAS_INFO: Record<Prioritas, { label: string; tone: "red" | "amber" | "green" | "blue" | "slate" }> = {
  utama: { label: "Prioritas utama", tone: "red" },
  perkuat: { label: "Perlu diperkuat", tone: "amber" },
  pertahankan: { label: "Sudah baik", tone: "green" },
  tinggi: { label: "Porsi besar", tone: "blue" },
  sedang: { label: "Porsi sedang", tone: "slate" },
};

/** Prioritas belajar: pakai hasil simulasi bila ada, bila belum pakai porsi soal. */
export function prioritas(porsi: number, total: number, percent: number | null): Prioritas {
  if (percent !== null) return percent < 65 ? "utama" : percent < 80 ? "perkuat" : "pertahankan";
  return porsi / total >= 0.2 ? "tinggi" : "sedang";
}
