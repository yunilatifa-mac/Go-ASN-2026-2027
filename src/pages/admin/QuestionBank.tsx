import { Download, Pencil, Plus, Search, Trash2, Upload } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { useToast } from "@/components/Toast";
import {
  Alert, Badge, Button, Card, ConfirmDialog, EmptyState, ErrorState, Field, Input, Loading, Modal, PageHeader, Select, Table, Td, Textarea, Th,
} from "@/components/ui";
import { downloadCsv, today } from "@/lib/csv";
import { fmtDate } from "@/lib/format";
import { errorMessage, supabase } from "@/lib/supabase";
import type { ExamCategory, ExamKind, Question, QuestionBank } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";

const PAGE = 50;

export default function QuestionBankPage() {
  const toast = useToast();
  const [bank, setBank] = useState("");
  const [subtest, setSubtest] = useState("");
  const [difficulty, setDifficulty] = useState("");
  const [q, setQ] = useState("");
  const [debounced, setDebounced] = useState("");
  const [page, setPage] = useState(0);
  const [bankForm, setBankForm] = useState<QuestionBank | "new" | null>(null);
  const [del, setDel] = useState<Question | null>(null);
  const [delBank, setDelBank] = useState<QuestionBank | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => { const t = setTimeout(() => setDebounced(q), 350); return () => clearTimeout(t); }, [q]);
  useEffect(() => setPage(0), [bank, subtest, difficulty, debounced]);

  const meta = useAsync(async () => {
    const [banks, cats] = await Promise.all([
      supabase.from("question_banks").select("*, questions(count)").order("created_at").then(unwrap),
      supabase.from("exam_categories").select("*").order("sort_order").then(unwrap),
    ]);
    return { banks: banks as (QuestionBank & { questions: { count: number }[] })[], cats: cats as ExamCategory[] };
  }, []);

  const list = useAsync(async () => {
    let query = supabase.from("questions").select("*, answer_options(label, weight)", { count: "exact" })
      .order("code").range(page * PAGE, page * PAGE + PAGE - 1);
    if (bank) query = query.eq("bank_id", bank);
    if (subtest) query = query.eq("subtest", subtest);
    if (difficulty) query = query.eq("difficulty", difficulty);
    if (debounced) query = query.or(`code.ilike.%${debounced.replace(/[%,()]/g, "")}%,question_text.ilike.%${debounced.replace(/[%,()]/g, "")}%,submateri.ilike.%${debounced.replace(/[%,()]/g, "")}%`);
    const { data, error, count } = await query;
    if (error) throw error;
    return { rows: data as (Question & { answer_options: { label: string; weight: number }[] })[], count: count ?? 0 };
  }, [bank, subtest, difficulty, debounced, page]);

  const bankName = useMemo(() => new Map((meta.data?.banks ?? []).map((b) => [b.id, b.name])), [meta.data]);

  async function exportCsv() {
    setBusy(true);
    try {
      let query = supabase.from("questions").select("*, answer_options(label, option_text, weight), explanations(content)").order("code").range(0, 9999);
      if (bank) query = query.eq("bank_id", bank);
      if (subtest) query = query.eq("subtest", subtest);
      const rows = unwrap(await query) as (Question & { answer_options: { label: string; option_text: string; weight: number }[]; explanations: { content: string } | null })[];
      downloadCsv(`bank-soal-${today()}`, rows.map((r) => {
        const o = (l: string) => r.answer_options.find((x) => x.label === l);
        const isTkp = r.subtest === "TKP";
        return {
          id: r.code, bank: bankName.get(r.bank_id) ?? "", kategori: r.subtest, materi: r.materi, submateri: r.submateri, kesulitan: r.difficulty,
          pertanyaan: r.question_text, gambar_url: r.image_url ?? "",
          opsi_a: o("A")?.option_text ?? "", opsi_b: o("B")?.option_text ?? "", opsi_c: o("C")?.option_text ?? "", opsi_d: o("D")?.option_text ?? "", opsi_e: o("E")?.option_text ?? "",
          kunci: isTkp ? "" : r.answer_options.find((x) => x.weight > 0)?.label ?? "",
          bobot_a: isTkp ? o("A")?.weight ?? "" : "", bobot_b: isTkp ? o("B")?.weight ?? "" : "", bobot_c: isTkp ? o("C")?.weight ?? "" : "",
          bobot_d: isTkp ? o("D")?.weight ?? "" : "", bobot_e: isTkp ? o("E")?.weight ?? "" : "",
          pembahasan: r.explanations?.content ?? "",
        };
      }));
    } catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  return (
    <div>
      <PageHeader title="Bank Soal" subtitle="Tambah, ubah, dan kelola soal beserta kunci, bobot TKP, gambar, dan pembahasan."
        actions={<>
          <Button variant="outline" icon={<Download className="h-4 w-4" />} onClick={exportCsv} loading={busy}>Ekspor CSV</Button>
          <Link to="/admin/impor"><Button variant="outline" icon={<Upload className="h-4 w-4" />}>Impor massal</Button></Link>
          <Link to={`/admin/soal/baru${bank ? `?bank=${bank}` : ""}`}><Button icon={<Plus className="h-4 w-4" />}>Tambah soal</Button></Link>
        </>} />

      <div className="mb-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        {meta.data?.banks.map((b) => (
          <Card key={b.id} className={`cursor-pointer p-4 transition ${bank === b.id ? "ring-2 ring-royal" : "hover:shadow-lg"}`} onClick={() => setBank(bank === b.id ? "" : b.id)}>
            <div className="flex items-start justify-between gap-2">
              <div className="min-w-0">
                <Badge tone={b.exam_kind === "SKD" ? "blue" : "green"}>{b.exam_kind}</Badge>
                <div className="mt-1 truncate font-bold text-navy">{b.name}</div>
                <div className="text-xs text-slate-500">{b.questions?.[0]?.count ?? 0} soal · {fmtDate(b.created_at)}</div>
              </div>
              <div className="flex" onClick={(e) => e.stopPropagation()}>
                <button className="rounded p-1 text-slate-400 hover:text-navy" onClick={() => setBankForm(b)} title="Ubah"><Pencil className="h-4 w-4" /></button>
                <button className="rounded p-1 text-slate-400 hover:text-red-600" onClick={() => setDelBank(b)} title="Hapus"><Trash2 className="h-4 w-4" /></button>
              </div>
            </div>
          </Card>
        ))}
        <button onClick={() => setBankForm("new")} className="flex items-center justify-center gap-2 rounded-2xl border-2 border-dashed border-slate-300 p-4 text-sm font-semibold text-slate-500 hover:border-royal hover:text-royal">
          <Plus className="h-4 w-4" /> Bank soal baru
        </button>
      </div>

      <div className="mb-4 flex flex-wrap gap-2">
        <div className="relative w-full max-w-xs"><Search className="pointer-events-none absolute left-3 top-3 h-4 w-4 text-slate-400" />
          <Input className="pl-9" placeholder="Cari kode, teks, submateri…" value={q} onChange={(e) => setQ(e.target.value)} /></div>
        <Select className="!w-auto" value={subtest} onChange={(e) => setSubtest(e.target.value)}>
          <option value="">Semua kategori</option><option>TWK</option><option>TIU</option><option>TKP</option><option>SKB</option>
        </Select>
        <Select className="!w-auto" value={difficulty} onChange={(e) => setDifficulty(e.target.value)}>
          <option value="">Semua tingkat</option><option value="mudah">Mudah</option><option value="sedang">Sedang</option><option value="sulit">Sulit</option>
        </Select>
      </div>

      {list.loading ? <Loading /> : list.error ? <ErrorState message={list.error} onRetry={list.reload} /> : !list.data?.rows.length ? (
        <EmptyState title="Belum ada soal" description="Tambahkan soal satu per satu atau impor dari CSV."
          action={<Link to="/admin/soal/baru"><Button>Tambah soal</Button></Link>} />
      ) : (
        <>
          <Table>
            <thead><tr><Th>ID</Th><Th>Kategori</Th><Th>Materi / Submateri</Th><Th>Pertanyaan</Th><Th>Kunci/Bobot</Th><Th>Tingkat</Th><Th>Aksi</Th></tr></thead>
            <tbody>
              {list.data.rows.map((r) => (
                <tr key={r.id} className="hover:bg-slate-50">
                  <Td className="whitespace-nowrap font-mono text-xs">{r.code}</Td>
                  <Td><Badge tone="blue">{r.subtest}</Badge></Td>
                  <Td className="text-xs">{r.materi}<div className="text-slate-500">{r.submateri}</div></Td>
                  <Td className="max-w-md"><p className="line-clamp-2 text-sm">{r.question_text}</p>{r.image_url && <Badge tone="gold" className="mt-1">Bergambar</Badge>}</Td>
                  <Td className="whitespace-nowrap text-xs">{r.subtest === "TKP"
                    ? [...r.answer_options].sort((a, b) => a.label.localeCompare(b.label)).map((o) => `${o.label}${o.weight}`).join(" ")
                    : r.answer_options.find((o) => o.weight > 0)?.label ?? <span className="text-red-600">belum ada</span>}</Td>
                  <Td className="text-xs capitalize">{r.difficulty}</Td>
                  <Td><div className="flex gap-1">
                    <Link to={`/admin/soal/${r.id}`}><Button size="sm" variant="ghost"><Pencil className="h-4 w-4" /></Button></Link>
                    <Button size="sm" variant="ghost" className="text-red-600" onClick={() => setDel(r)}><Trash2 className="h-4 w-4" /></Button>
                  </div></Td>
                </tr>
              ))}
            </tbody>
          </Table>
          <div className="mt-3 flex items-center justify-between text-sm text-slate-500">
            <span>{page * PAGE + 1}–{Math.min((page + 1) * PAGE, list.data.count)} dari {list.data.count} soal</span>
            <div className="flex gap-2">
              <Button size="sm" variant="outline" disabled={page === 0} onClick={() => setPage(page - 1)}>Sebelumnya</Button>
              <Button size="sm" variant="outline" disabled={(page + 1) * PAGE >= list.data.count} onClick={() => setPage(page + 1)}>Berikutnya</Button>
            </div>
          </div>
        </>
      )}

      {bankForm && <BankForm bank={bankForm === "new" ? null : bankForm} cats={meta.data?.cats ?? []} onClose={() => setBankForm(null)} onSaved={() => { setBankForm(null); meta.reload(); }} />}
      <ConfirmDialog open={!!del} tone="danger" title="Hapus soal?" confirmLabel="Hapus" loading={busy}
        message={<>Soal <strong>{del?.code}</strong> akan dihapus dari bank soal dan semua paket. Riwayat jawaban peserta pada soal ini ikut terhapus.</>}
        onClose={() => setDel(null)}
        onConfirm={async () => {
          setBusy(true);
          try { unwrap(await supabase.from("questions").delete().eq("id", del!.id)); toast("Soal dihapus"); setDel(null); list.reload(); meta.reload(); }
          catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
        }} />
      <ConfirmDialog open={!!delBank} tone="danger" title="Hapus bank soal?" confirmLabel="Hapus bank & semua soalnya" loading={busy}
        message={<>Bank <strong>{delBank?.name}</strong> dan seluruh soal di dalamnya akan dihapus permanen.</>}
        onClose={() => setDelBank(null)}
        onConfirm={async () => {
          setBusy(true);
          try { unwrap(await supabase.from("question_banks").delete().eq("id", delBank!.id)); toast("Bank soal dihapus"); setDelBank(null); setBank(""); meta.reload(); list.reload(); }
          catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
        }} />
    </div>
  );
}

function BankForm({ bank, cats, onClose, onSaved }: { bank: QuestionBank | null; cats: ExamCategory[]; onClose: () => void; onSaved: () => void }) {
  const [f, setF] = useState({ name: bank?.name ?? "", exam_kind: (bank?.exam_kind ?? "SKD") as ExamKind, category_id: bank?.category_id ?? "", description: bank?.description ?? "" });
  const [err, setErr] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  async function save() {
    if (f.name.trim().length < 3) { setErr("Nama bank minimal 3 karakter."); return; }
    setSaving(true);
    try {
      const row = { ...f, name: f.name.trim(), category_id: f.category_id || null, description: f.description || null };
      unwrap(bank ? await supabase.from("question_banks").update(row).eq("id", bank.id) : await supabase.from("question_banks").insert(row));
      onSaved();
    } catch (e) { setErr(errorMessage(e)); } finally { setSaving(false); }
  }
  return (
    <Modal open onClose={onClose} title={bank ? "Ubah bank soal" : "Bank soal baru"}
      footer={<><Button variant="outline" onClick={onClose}>Batal</Button><Button onClick={save} loading={saving}>Simpan</Button></>}>
      <div className="space-y-4">
        <Field label="Nama bank soal" required><Input value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
        <Field label="Jenis ujian"><Select value={f.exam_kind} disabled={!!bank} onChange={(e) => setF({ ...f, exam_kind: e.target.value as ExamKind, category_id: "" })}><option value="SKD">SKD</option><option value="SKB">SKB</option></Select></Field>
        <Field label="Kategori / formasi"><Select value={f.category_id} onChange={(e) => setF({ ...f, category_id: e.target.value })}>
          <option value="">–</option>{cats.filter((c) => c.exam_kind === f.exam_kind).map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}</Select></Field>
        <Field label="Keterangan"><Textarea value={f.description} onChange={(e) => setF({ ...f, description: e.target.value })} /></Field>
        {err && <Alert tone="error">{err}</Alert>}
      </div>
    </Modal>
  );
}
