import clsx from "clsx";
import { ArrowLeft, CheckCircle2, Minus, Pencil, Plus, Search, Shuffle, XCircle } from "lucide-react";
import { useMemo, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { useToast } from "@/components/Toast";
import { Alert, Badge, Button, Card, ErrorState, Input, Loading, PageHeader, Select, Toggle } from "@/components/ui";
import { NEED_LABELS } from "@/lib/format";
import { errorMessage, rpc, supabase } from "@/lib/supabase";
import type { ExamCategory, ExamPackage, ExamRule, QuestionBank, ScoreSetting, Subtest } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";
import { PackageForm } from "./Packages";

const ORDER: Subtest[] = ["TWK", "TIU", "TKP", "SKB"];
interface QLite { id: string; code: string; bank_id: string; subtest: Subtest; materi: string; submateri: string; difficulty: string; question_text: string }

export default function PackageEditor() {
  const { packageId = "" } = useParams();
  const toast = useToast();
  const [filters, setFilters] = useState({ bank: "", subtest: "", materi: "", difficulty: "", q: "" });
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [busy, setBusy] = useState(false);
  const [editing, setEditing] = useState(false);

  const { data, loading, error, reload, setData } = useAsync(async () => {
    const [pkg, pq, banks, settings, cats, rules] = await Promise.all([
      supabase.from("exam_packages").select("*").eq("id", packageId).single().then(unwrap),
      supabase.from("package_questions").select("question_id, position").eq("package_id", packageId).then(unwrap),
      supabase.from("question_banks").select("*").order("name").then(unwrap),
      supabase.from("score_settings").select("*").then(unwrap),
      supabase.from("exam_categories").select("*").order("sort_order").then(unwrap),
      supabase.from("exam_rules").select("*").then(unwrap),
    ]);
    const p = pkg as ExamPackage;
    let qq = supabase.from("questions").select("id, code, bank_id, subtest, materi, submateri, difficulty, question_text").order("code").range(0, 9999);
    qq = p.exam_kind === "SKB" ? qq.eq("subtest", "SKB") : qq.neq("subtest", "SKB");
    const questions = unwrap(await qq) as QLite[];
    const problems = await rpc<string[]>("validate_package", { p_package_id: packageId });
    return {
      pkg: p, inPkg: new Map((pq as { question_id: string; position: number }[]).map((x) => [x.question_id, x.position])),
      banks: banks as QuestionBank[], settings: settings as ScoreSetting[], questions, problems,
      cats: cats as ExamCategory[], rules: rules as ExamRule[],
    };
  }, [packageId]);

  const available = useMemo(() => (data?.questions ?? []).filter((q) => !data!.inPkg.has(q.id)
    && (!filters.bank || q.bank_id === filters.bank) && (!filters.subtest || q.subtest === filters.subtest)
    && (!filters.materi || q.materi === filters.materi) && (!filters.difficulty || q.difficulty === filters.difficulty)
    && (!filters.q || (q.code + " " + q.question_text).toLowerCase().includes(filters.q.toLowerCase()))), [data, filters]);
  const current = useMemo(() => (data?.questions ?? []).filter((q) => data!.inPkg.has(q.id))
    .sort((a, b) => ORDER.indexOf(a.subtest) - ORDER.indexOf(b.subtest) || (data!.inPkg.get(a.id)! - data!.inPkg.get(b.id)!)), [data]);
  const materiOptions = useMemo(() => [...new Set((data?.questions ?? []).filter((q) => !filters.subtest || q.subtest === filters.subtest).map((q) => q.materi))].sort(), [data, filters.subtest]);

  if (loading) return <Loading />;
  if (error) return <ErrorState message={error} onRetry={reload} />;
  const { pkg, settings } = data!;
  const required = (s: Subtest) => pkg.mode !== "simulasi" ? null : pkg.exam_kind === "SKB" ? pkg.skb_question_count : settings.find((x) => x.subtest === s)?.question_count ?? null;
  const subtests: Subtest[] = pkg.exam_kind === "SKB" ? ["SKB"] : ["TWK", "TIU", "TKP"];
  const countOf = (s: Subtest) => current.filter((q) => q.subtest === s).length;

  async function refreshProblems() {
    const problems = await rpc<string[]>("validate_package", { p_package_id: packageId });
    setData((d) => (d ? { ...d, problems } : d));
  }

  async function add(ids: string[]) {
    if (!ids.length) return;
    setBusy(true);
    try {
      let pos = Math.max(0, ...data!.inPkg.values());
      const rows = ids.map((id) => ({ package_id: packageId, question_id: id, position: ++pos }));
      unwrap(await supabase.from("package_questions").insert(rows));
      setData((d) => { if (!d) return d; const m = new Map(d.inPkg); rows.forEach((r) => m.set(r.question_id, r.position)); return { ...d, inPkg: m }; });
      setSelected(new Set());
      toast(`${ids.length} soal ditambahkan`);
      await refreshProblems();
    } catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  async function remove(ids: string[]) {
    if (pkg.is_published && pkg.mode === "simulasi") { toast("Tarik paket dari peserta (nonaktifkan Terbit) sebelum mengurangi soal.", "error"); return; }
    setBusy(true);
    try {
      unwrap(await supabase.from("package_questions").delete().eq("package_id", packageId).in("question_id", ids));
      setData((d) => { if (!d) return d; const m = new Map(d.inPkg); ids.forEach((i) => m.delete(i)); return { ...d, inPkg: m }; });
      await refreshProblems();
    } catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  async function autoFill() {
    const ids: string[] = [];
    for (const s of subtests) {
      const need = (required(s) ?? 0) - countOf(s);
      if (need <= 0) continue;
      const pool = available.filter((q) => q.subtest === s).sort(() => Math.random() - 0.5);
      if (pool.length < need) { toast(`Soal ${s} di filter saat ini hanya ${pool.length}, butuh ${need}.`, "error"); return; }
      ids.push(...pool.slice(0, need).map((q) => q.id));
    }
    if (!ids.length) { toast("Jumlah soal sudah sesuai ketentuan.", "info"); return; }
    await add(ids);
  }

  async function setPublished(v: boolean) {
    setBusy(true);
    try {
      unwrap(await supabase.from("exam_packages").update({ is_published: v }).eq("id", packageId));
      setData((d) => (d ? { ...d, pkg: { ...d.pkg, is_published: v } } : d));
      toast(v ? "Paket diterbitkan untuk peserta" : "Paket ditarik dari peserta");
    } catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  return (
    <div>
      <Link to="/admin/paket" className="mb-4 inline-flex items-center gap-1 text-sm font-semibold text-royal"><ArrowLeft className="h-4 w-4" /> Semua paket</Link>
      <PageHeader title={pkg.title}
        subtitle={`${pkg.exam_kind} · ${pkg.mode} · ${pkg.exam_kind === "SKD" ? `kebutuhan ${NEED_LABELS[pkg.need_type]} · ` : ""}${pkg.duration_minutes} menit`}
        actions={<>
          <Button variant="outline" icon={<Pencil className="h-4 w-4" />} onClick={() => setEditing(true)}>Ubah pengaturan</Button>
          <div className="flex items-center rounded-xl border border-slate-200 bg-white px-3"><Toggle checked={pkg.is_published} disabled={busy || (!pkg.is_published && data!.problems.length > 0)} onChange={setPublished} label="Terbit" /></div>
        </>} />

      <Card className="mb-6">
        <div className="grid gap-4 sm:grid-cols-3 lg:grid-cols-4">
          {subtests.map((s) => {
            const req = required(s); const n = countOf(s);
            return (
              <div key={s} className="rounded-xl bg-slate-50 p-3">
                <div className="text-xs font-semibold text-slate-500">{s}</div>
                <div className={clsx("text-2xl font-bold", req === null ? "text-navy" : n === req ? "text-emerald-600" : "text-red-600")}>{n}{req !== null && <span className="text-sm text-slate-400"> / {req}</span>}</div>
              </div>
            );
          })}
          <div className="flex items-center">
            <Button variant="gold" icon={<Shuffle className="h-4 w-4" />} onClick={autoFill} loading={busy} disabled={pkg.mode !== "simulasi"}>Isi otomatis sesuai ketentuan</Button>
          </div>
        </div>
        <div className="mt-4">
          {data!.problems.length === 0 ? (
            <Alert tone="success"><CheckCircle2 className="mr-1 inline h-4 w-4" /> Paket memenuhi ketentuan dan siap diterbitkan.</Alert>
          ) : (
            <Alert tone="warning">
              <div className="mb-1 flex items-center gap-1 font-semibold"><XCircle className="h-4 w-4" /> Belum dapat diterbitkan:</div>
              <ul className="list-disc pl-5">{data!.problems.slice(0, 8).map((p) => <li key={p}>{p}</li>)}</ul>
            </Alert>
          )}
        </div>
      </Card>

      <div className="grid gap-6 xl:grid-cols-2">
        <Card>
          <h2 className="mb-3 font-bold text-navy">Soal dalam paket ({current.length})</h2>
          <div className="max-h-[620px] space-y-1.5 overflow-y-auto pr-1">
            {current.length === 0 && <p className="text-sm text-slate-500">Belum ada soal. Tambahkan dari bank soal di sebelah kanan.</p>}
            {current.map((q, i) => (
              <div key={q.id} className="flex items-start gap-2 rounded-lg border border-slate-200 px-3 py-2 text-sm">
                <span className="w-7 shrink-0 text-xs font-bold text-slate-400">{i + 1}</span>
                <div className="min-w-0 flex-1">
                  <div className="flex flex-wrap gap-1"><Badge tone="blue">{q.subtest}</Badge><span className="font-mono text-xs text-slate-500">{q.code}</span><span className="text-xs text-slate-500">{q.submateri}</span></div>
                  <p className="mt-0.5 line-clamp-2 text-slate-700">{q.question_text}</p>
                </div>
                <Button size="sm" variant="ghost" className="text-red-600" disabled={busy} onClick={() => remove([q.id])} title="Keluarkan"><Minus className="h-4 w-4" /></Button>
              </div>
            ))}
          </div>
        </Card>

        <Card>
          <div className="mb-3 flex items-center justify-between">
            <h2 className="font-bold text-navy">Bank soal ({available.length})</h2>
            <Button size="sm" icon={<Plus className="h-4 w-4" />} disabled={!selected.size || busy} onClick={() => add([...selected])}>Tambah {selected.size || ""}</Button>
          </div>
          <div className="mb-3 grid gap-2 sm:grid-cols-2">
            <Select value={filters.bank} onChange={(e) => setFilters({ ...filters, bank: e.target.value })}>
              <option value="">Semua bank soal</option>
              {data!.banks.filter((b) => b.exam_kind === pkg.exam_kind).map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
            </Select>
            {pkg.exam_kind === "SKD" && (
              <Select value={filters.subtest} onChange={(e) => setFilters({ ...filters, subtest: e.target.value, materi: "" })}>
                <option value="">Semua subtes</option><option>TWK</option><option>TIU</option><option>TKP</option>
              </Select>
            )}
            <Select value={filters.materi} onChange={(e) => setFilters({ ...filters, materi: e.target.value })}>
              <option value="">Semua materi</option>{materiOptions.map((m) => <option key={m}>{m}</option>)}
            </Select>
            <Select value={filters.difficulty} onChange={(e) => setFilters({ ...filters, difficulty: e.target.value })}>
              <option value="">Semua tingkat</option><option value="mudah">Mudah</option><option value="sedang">Sedang</option><option value="sulit">Sulit</option>
            </Select>
            <div className="relative sm:col-span-2">
              <Search className="pointer-events-none absolute left-3 top-3 h-4 w-4 text-slate-400" />
              <Input className="pl-9" placeholder="Cari kode atau teks soal…" value={filters.q} onChange={(e) => setFilters({ ...filters, q: e.target.value })} />
            </div>
          </div>
          <label className="mb-2 flex items-center gap-2 text-sm">
            <input type="checkbox" checked={available.length > 0 && available.slice(0, 200).every((q) => selected.has(q.id))}
              onChange={(e) => setSelected(e.target.checked ? new Set(available.slice(0, 200).map((q) => q.id)) : new Set())} />
            Pilih semua yang tampil (maks. 200)
          </label>
          <div className="max-h-[520px] space-y-1.5 overflow-y-auto pr-1">
            {available.length === 0 && <p className="text-sm text-slate-500">Tidak ada soal lain yang cocok. Tambahkan soal di menu Bank Soal.</p>}
            {available.slice(0, 300).map((q) => (
              <label key={q.id} className={clsx("flex cursor-pointer items-start gap-2 rounded-lg border px-3 py-2 text-sm", selected.has(q.id) ? "border-royal bg-royal-50" : "border-slate-200")}>
                <input type="checkbox" className="mt-1" checked={selected.has(q.id)} onChange={(e) => {
                  const s = new Set(selected); if (e.target.checked) s.add(q.id); else s.delete(q.id); setSelected(s);
                }} />
                <div className="min-w-0 flex-1">
                  <div className="flex flex-wrap gap-1"><Badge tone="blue">{q.subtest}</Badge><span className="font-mono text-xs text-slate-500">{q.code}</span><span className="text-xs text-slate-500">{q.materi} · {q.submateri} · {q.difficulty}</span></div>
                  <p className="mt-0.5 line-clamp-2 text-slate-700">{q.question_text}</p>
                </div>
              </label>
            ))}
            {available.length > 300 && <p className="text-center text-xs text-slate-500">Menampilkan 300 dari {available.length}. Persempit filter.</p>}
          </div>
        </Card>
      </div>
      {editing && <PackageForm pkg={pkg} cats={data!.cats} rules={data!.rules} onClose={() => setEditing(false)} onSaved={() => { setEditing(false); reload(); }} />}
    </div>
  );
}
