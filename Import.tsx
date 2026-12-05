import { Download, FileUp, Upload } from "lucide-react";
import { useState } from "react";
import { useToast } from "@/components/Toast";
import { Alert, Badge, Button, Card, Field, Input, Loading, PageHeader, Select, Table, Td, Th } from "@/components/ui";
import { downloadCsv, parseCsvFile } from "@/lib/csv";
import { errorMessage, supabase } from "@/lib/supabase";
import type { QuestionBank, Subtest } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";

interface Raw { [k: string]: string }
interface Parsed {
  row: number; code: string; subtest: Subtest; materi: string; submateri: string; difficulty: string; question_text: string; image_url: string | null;
  options: { label: string; option_text: string; weight: number }[]; explanation: string; errors: string[];
}

const L = ["a", "b", "c", "d", "e"];

function parseRow(r: Raw, i: number, bankKind: "SKD" | "SKB"): Parsed {
  const errors: string[] = [];
  const subtest = (r.kategori ?? "").trim().toUpperCase() as Subtest;
  if (!["TWK", "TIU", "TKP", "SKB"].includes(subtest)) errors.push("kategori harus TWK/TIU/TKP/SKB");
  else if ((bankKind === "SKB") !== (subtest === "SKB")) errors.push(`kategori ${subtest} tidak sesuai bank ${bankKind}`);
  const difficulty = (r.kesulitan ?? "sedang").trim().toLowerCase() || "sedang";
  if (!["mudah", "sedang", "sulit"].includes(difficulty)) errors.push("kesulitan: mudah/sedang/sulit");
  if (!r.materi?.trim()) errors.push("materi kosong");
  if (!r.submateri?.trim()) errors.push("submateri kosong");
  if (!r.pertanyaan?.trim()) errors.push("pertanyaan kosong");
  if (!r.pembahasan?.trim()) errors.push("pembahasan kosong");
  const used = L.filter((l) => (r[`opsi_${l}`] ?? "").trim() !== "");
  if (used.length < (subtest === "SKB" ? 4 : 5)) errors.push(subtest === "SKB" ? "minimal 4 pilihan (A–D)" : "wajib 5 pilihan (A–E)");
  if (used.some((l, idx) => l !== L[idx])) errors.push("pilihan harus berurutan mulai A");
  let options: Parsed["options"] = [];
  if (subtest === "TKP") {
    options = used.map((l) => ({ label: l.toUpperCase(), option_text: r[`opsi_${l}`].trim(), weight: Number(r[`bobot_${l}`]) }));
    const ws = options.map((o) => o.weight);
    if (ws.some((w) => !Number.isInteger(w) || w < 1 || w > 5)) errors.push("bobot_a–bobot_e wajib 1–5");
    else if (new Set(ws).size !== ws.length) errors.push("bobot TKP harus berbeda");
  } else {
    const key = (r.kunci ?? "").trim().toUpperCase();
    if (!used.map((l) => l.toUpperCase()).includes(key)) errors.push("kunci harus salah satu pilihan yang terisi");
    options = used.map((l) => ({ label: l.toUpperCase(), option_text: r[`opsi_${l}`].trim(), weight: l.toUpperCase() === key ? 5 : 0 }));
  }
  return {
    row: i + 2, code: (r.id ?? "").trim(), subtest, materi: (r.materi ?? "").trim(), submateri: (r.submateri ?? "").trim(), difficulty,
    question_text: (r.pertanyaan ?? "").trim(), image_url: (r.gambar_url ?? "").trim() || null, options, explanation: (r.pembahasan ?? "").trim(), errors,
  };
}

export default function ImportPage() {
  const toast = useToast();
  const [bankId, setBankId] = useState("");
  const [rows, setRows] = useState<Parsed[]>([]);
  const [fileErr, setFileErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState<string | null>(null);
  const banks = useAsync(async () => unwrap(await supabase.from("question_banks").select("*").order("name")) as QuestionBank[], []);
  const bank = banks.data?.find((b) => b.id === bankId);
  const valid = rows.filter((r) => !r.errors.length);

  async function onFile(file: File) {
    setFileErr(null); setRows([]);
    if (!bank) { setFileErr("Pilih bank soal tujuan terlebih dahulu."); return; }
    try {
      const raw = await parseCsvFile<Raw>(file);
      if (!raw.length) throw new Error("File kosong.");
      if (raw.length > 2000) throw new Error("Maksimal 2.000 soal per impor.");
      const parsed = raw.map((r, i) => parseRow(r, i, bank.exam_kind));
      const codes = parsed.filter((p) => p.code).map((p) => p.code);
      const dup = codes.filter((c, i) => codes.indexOf(c) !== i);
      parsed.forEach((p) => { if (p.code && dup.includes(p.code)) p.errors.push("ID ganda di file"); });
      if (codes.length) {
        const existing = new Set<string>();
        for (let i = 0; i < codes.length; i += 200) {
          const res = unwrap(await supabase.from("questions").select("code").in("code", codes.slice(i, i + 200))) as { code: string }[];
          res.forEach((x) => existing.add(x.code));
        }
        parsed.forEach((p) => { if (p.code && existing.has(p.code)) p.errors.push("ID sudah ada di bank soal"); });
      }
      setRows(parsed);
    } catch (e) { setFileErr(errorMessage(e)); }
  }

  async function runImport() {
    setBusy(true);
    try {
      // kode otomatis untuk baris tanpa ID
      const counters: Partial<Record<Subtest, number>> = {};
      for (const s of ["TWK", "TIU", "TKP", "SKB"] as Subtest[]) {
        if (!valid.some((v) => v.subtest === s && !v.code)) continue;
        const { data } = await supabase.from("questions").select("code").like("code", `${s}-%`).order("code", { ascending: false }).limit(50);
        counters[s] = (data ?? []).reduce((m, r) => Math.max(m, Number((r.code as string).split("-").pop()) || 0), 0);
      }
      const items = valid.map((v) => ({ ...v, code: v.code || `${v.subtest}-${String(++counters[v.subtest]!).padStart(4, "0")}` }));
      let done = 0;
      for (let i = 0; i < items.length; i += 100) {
        const chunk = items.slice(i, i + 100);
        const inserted = unwrap(await supabase.from("questions").insert(chunk.map((c) => ({
          bank_id: bankId, code: c.code, subtest: c.subtest, materi: c.materi, submateri: c.submateri,
          difficulty: c.difficulty, question_text: c.question_text, image_url: c.image_url,
        }))).select("id, code")) as { id: string; code: string }[];
        const idOf = new Map(inserted.map((x) => [x.code, x.id]));
        unwrap(await supabase.from("answer_options").insert(chunk.flatMap((c) => c.options.map((o) => ({ ...o, question_id: idOf.get(c.code) })))));
        unwrap(await supabase.from("explanations").insert(chunk.map((c) => ({ question_id: idOf.get(c.code), content: c.explanation }))));
        done += chunk.length;
        setProgress(`${done} / ${items.length} soal diimpor…`);
      }
      toast(`${items.length} soal berhasil diimpor`);
      setRows([]);
      setProgress(null);
    } catch (e) {
      toast(errorMessage(e), "error");
      setProgress(null);
    } finally { setBusy(false); }
  }

  const template = () => downloadCsv("template-impor-soal", [
    { id: "", kategori: "TWK", materi: "Empat Konsensus Kebangsaan", submateri: "Pancasila", kesulitan: "sedang", pertanyaan: "Teks pertanyaan TWK/TIU…", gambar_url: "",
      opsi_a: "Pilihan A", opsi_b: "Pilihan B", opsi_c: "Pilihan C", opsi_d: "Pilihan D", opsi_e: "Pilihan E", kunci: "C",
      bobot_a: "", bobot_b: "", bobot_c: "", bobot_d: "", bobot_e: "", pembahasan: "Penjelasan jawaban." },
    { id: "", kategori: "TKP", materi: "Pelayanan Publik", submateri: "Orientasi pelayanan", kesulitan: "sedang", pertanyaan: "Teks situasi TKP…", gambar_url: "",
      opsi_a: "Respons A", opsi_b: "Respons B", opsi_c: "Respons C", opsi_d: "Respons D", opsi_e: "Respons E", kunci: "",
      bobot_a: "3", bobot_b: "5", bobot_c: "1", bobot_d: "4", bobot_e: "2", pembahasan: "Respons B paling ideal karena…" },
  ]);

  return (
    <div>
      <PageHeader title="Impor Soal Massal" subtitle="Unggah file CSV untuk menambahkan banyak soal sekaligus ke bank soal."
        actions={<Button variant="outline" icon={<Download className="h-4 w-4" />} onClick={template}>Unduh template CSV</Button>} />
      <Card className="mb-6 grid gap-4 md:grid-cols-2">
        <Field label="Bank soal tujuan" required>
          {banks.loading ? <Loading label="Memuat bank…" /> : (
            <Select value={bankId} onChange={(e) => { setBankId(e.target.value); setRows([]); }}>
              <option value="">– Pilih bank soal –</option>
              {banks.data?.map((b) => <option key={b.id} value={b.id}>{b.name} ({b.exam_kind})</option>)}
            </Select>
          )}
        </Field>
        <Field label="File CSV" hint="Pemisah koma atau titik koma, baris pertama berisi nama kolom.">
          <Input type="file" accept=".csv,text/csv" disabled={!bankId} onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ""; if (f) onFile(f); }} />
        </Field>
        <div className="md:col-span-2">
          <Alert tone="info">
            <strong>Kolom:</strong> id (opsional), kategori (TWK/TIU/TKP/SKB), materi, submateri, kesulitan (mudah/sedang/sulit), pertanyaan, gambar_url,
            opsi_a–opsi_e, <strong>kunci</strong> (A–E untuk TWK/TIU/SKB), <strong>bobot_a–bobot_e</strong> (1–5, khusus TKP), pembahasan.
            Gambar figural dapat diunggah dulu lewat editor soal lalu URL-nya dipakai di kolom gambar_url.
          </Alert>
        </div>
      </Card>
      {fileErr && <Alert tone="error" className="mb-4">{fileErr}</Alert>}
      {progress && <Alert tone="info" className="mb-4">{progress}</Alert>}

      {rows.length > 0 && (
        <>
          <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
            <div className="flex gap-2"><Badge tone="green">{valid.length} siap diimpor</Badge>{rows.length - valid.length > 0 && <Badge tone="red">{rows.length - valid.length} bermasalah</Badge>}</div>
            <Button icon={<Upload className="h-4 w-4" />} onClick={runImport} loading={busy} disabled={!valid.length}>Impor {valid.length} soal</Button>
          </div>
          <Table>
            <thead><tr><Th>Baris</Th><Th>Kategori</Th><Th>Materi</Th><Th>Pertanyaan</Th><Th>Kunci/Bobot</Th><Th>Status</Th></tr></thead>
            <tbody>
              {rows.slice(0, 300).map((r) => (
                <tr key={r.row} className={r.errors.length ? "bg-red-50/50" : ""}>
                  <Td>{r.row}</Td><Td>{r.subtest}</Td><Td className="text-xs">{r.materi}<div className="text-slate-500">{r.submateri}</div></Td>
                  <Td className="max-w-sm"><p className="line-clamp-2 text-sm">{r.question_text}</p></Td>
                  <Td className="text-xs">{r.subtest === "TKP" ? r.options.map((o) => `${o.label}${o.weight}`).join(" ") : r.options.find((o) => o.weight > 0)?.label}</Td>
                  <Td>{r.errors.length ? <span className="text-xs text-red-600">{r.errors.join("; ")}</span> : <Badge tone="green">OK</Badge>}</Td>
                </tr>
              ))}
            </tbody>
          </Table>
        </>
      )}
      {!rows.length && !fileErr && (
        <div className="flex flex-col items-center rounded-2xl border border-dashed border-slate-300 bg-white/60 py-12 text-center text-slate-500">
          <FileUp className="mb-2 h-8 w-8" />
          <p className="text-sm">Pilih bank soal lalu unggah file CSV untuk melihat pratinjau dan validasi.</p>
        </div>
      )}
    </div>
  );
}
