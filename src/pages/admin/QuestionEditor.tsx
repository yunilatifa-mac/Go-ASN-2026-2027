import clsx from "clsx";
import { ArrowLeft, Eye, ImagePlus, Save, X } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { Link, useNavigate, useParams, useSearchParams } from "react-router-dom";
import { Markdown, QuestionImage } from "@/components/Markdown";
import { useToast } from "@/components/Toast";
import { Alert, Button, Card, ErrorState, Field, Input, Loading, PageHeader, Select, Textarea, Toggle } from "@/components/ui";
import { KISI_KISI } from "@/lib/format";
import { uploadQuestionImage } from "@/lib/storage";
import { errorMessage, supabase } from "@/lib/supabase";
import type { Difficulty, Question, QuestionBank, Subtest } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";

const LABELS = ["A", "B", "C", "D", "E"] as const;
interface Opt { label: string; option_text: string; image_url: string | null; weight: number }

export async function nextCode(subtest: Subtest): Promise<string> {
  const { data } = await supabase.from("questions").select("code").like("code", `${subtest}-%`).order("code", { ascending: false }).limit(50);
  const max = (data ?? []).reduce((m, r) => Math.max(m, Number((r.code as string).split("-").pop()) || 0), 0);
  return `${subtest}-${String(max + 1).padStart(4, "0")}`;
}

function ImageInput({ value, onChange, folder, label }: { value: string | null; onChange: (v: string | null) => void; folder: string; label: string }) {
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  return (
    <div className="flex flex-wrap items-center gap-2">
      <label className={clsx("inline-flex cursor-pointer items-center gap-1.5 rounded-lg border border-slate-300 px-3 py-1.5 text-xs font-semibold text-navy hover:bg-slate-50", busy && "opacity-60")}>
        <ImagePlus className="h-4 w-4" /> {busy ? "Mengunggah…" : label}
        <input type="file" accept="image/*" className="hidden" disabled={busy} onChange={async (e) => {
          const file = e.target.files?.[0]; e.target.value = "";
          if (!file) return;
          setBusy(true);
          try { onChange(await uploadQuestionImage(file, folder)); } catch (err) { toast(errorMessage(err), "error"); } finally { setBusy(false); }
        }} />
      </label>
      {value && (
        <span className="flex items-center gap-1">
          <img src={value} alt="" className="h-10 rounded border" />
          <button type="button" className="rounded p-1 text-slate-400 hover:text-red-600" onClick={() => onChange(null)} title="Hapus gambar"><X className="h-4 w-4" /></button>
        </span>
      )}
    </div>
  );
}

export default function QuestionEditor() {
  const { questionId } = useParams();
  const [params] = useSearchParams();
  const navigate = useNavigate();
  const toast = useToast();
  const isNew = !questionId;
  const [preview, setPreview] = useState(false);
  const [saving, setSaving] = useState(false);
  const [err, setErr] = useState<string[]>([]);

  const { data, loading, error, reload } = useAsync(async () => {
    const banks = unwrap(await supabase.from("question_banks").select("*").order("name")) as QuestionBank[];
    if (isNew) return { banks, q: null, opts: [] as Opt[], expl: null as { content: string; image_url: string | null } | null };
    const q = unwrap(await supabase.from("questions").select("*").eq("id", questionId!).single()) as Question;
    const opts = unwrap(await supabase.from("answer_options").select("label, option_text, image_url, weight").eq("question_id", q.id).order("label")) as Opt[];
    const expl = unwrap(await supabase.from("explanations").select("content, image_url").eq("question_id", q.id).maybeSingle()) as { content: string; image_url: string | null } | null;
    return { banks, q, opts, expl };
  }, [questionId]);

  const [f, setF] = useState({
    bank_id: "", code: "", subtest: "TWK" as Subtest, materi: "", submateri: "", difficulty: "sedang" as Difficulty,
    question_text: "", image_url: null as string | null, explanation: "", explanation_image_url: null as string | null, useE: true,
  });
  const [opts, setOpts] = useState<Opt[]>(LABELS.map((l) => ({ label: l, option_text: "", image_url: null, weight: 0 })));

  useEffect(() => {
    if (!data) return;
    if (data.q) {
      setF({
        bank_id: data.q.bank_id, code: data.q.code, subtest: data.q.subtest, materi: data.q.materi, submateri: data.q.submateri,
        difficulty: data.q.difficulty, question_text: data.q.question_text, image_url: data.q.image_url,
        explanation: data.expl?.content ?? "", explanation_image_url: data.expl?.image_url ?? null, useE: data.opts.some((o) => o.label === "E"),
      });
      setOpts(LABELS.map((l) => data.opts.find((o) => o.label === l) ?? { label: l, option_text: "", image_url: null, weight: 0 }));
    } else {
      const bankId = params.get("bank") || data.banks[0]?.id || "";
      const bank = data.banks.find((b) => b.id === bankId);
      const subtest: Subtest = bank?.exam_kind === "SKB" ? "SKB" : "TWK";
      setF((s) => ({ ...s, bank_id: bankId, subtest }));
      nextCode(subtest).then((code) => setF((s) => (s.code ? s : { ...s, code })));
    }
  }, [data, params]);

  const bank = data?.banks.find((b) => b.id === f.bank_id);
  const isTkp = f.subtest === "TKP";
  const usedLabels = f.useE ? LABELS : LABELS.slice(0, 4);
  const materiList = useMemo(() => Object.keys(KISI_KISI[f.subtest] ?? {}), [f.subtest]);
  const subList = KISI_KISI[f.subtest]?.[f.materi] ?? [];

  async function changeSubtest(s: Subtest) {
    setF((x) => ({ ...x, subtest: s, materi: "", submateri: "", useE: s === "SKB" ? x.useE : true }));
    setOpts((o) => o.map((x) => ({ ...x, weight: s === "TKP" ? (x.weight || 0) : 0 })));
    if (isNew) {
      setF((x) => ({ ...x, code: "" }));
      nextCode(s).then((code) => setF((x) => ({ ...x, code })));
    }
  }

  function validate(): string[] {
    const e: string[] = [];
    if (!f.bank_id) e.push("Pilih bank soal.");
    if (!/^[A-Za-z0-9._-]{3,40}$/.test(f.code)) e.push("ID soal 3–40 karakter (huruf, angka, titik, strip).");
    if (!f.materi.trim()) e.push("Materi wajib diisi.");
    if (!f.submateri.trim()) e.push("Submateri wajib diisi.");
    if (!f.question_text.trim()) e.push("Teks pertanyaan wajib diisi.");
    if (!f.explanation.trim()) e.push("Pembahasan wajib diisi.");
    const used = opts.filter((o) => usedLabels.includes(o.label as typeof LABELS[number]));
    used.forEach((o) => { if (!o.option_text.trim() && !o.image_url) e.push(`Pilihan ${o.label} wajib berisi teks atau gambar.`); });
    if (isTkp) {
      if (used.some((o) => o.weight < 1 || o.weight > 5)) e.push("Setiap pilihan TKP wajib berbobot 1–5.");
      if (new Set(used.map((o) => o.weight)).size !== used.length) e.push("Bobot pilihan TKP harus berbeda (1, 2, 3, 4, 5).");
    } else if (used.filter((o) => o.weight > 0).length !== 1) e.push("Tentukan tepat satu kunci jawaban.");
    return e;
  }

  async function save() {
    const e = validate();
    setErr(e);
    if (e.length) { window.scrollTo({ top: 0, behavior: "smooth" }); return; }
    setSaving(true);
    try {
      const row = {
        bank_id: f.bank_id, code: f.code.trim(), subtest: f.subtest, materi: f.materi.trim(), submateri: f.submateri.trim(),
        difficulty: f.difficulty, question_text: f.question_text.trim(), image_url: f.image_url,
      };
      let id = questionId;
      if (isNew) id = (unwrap(await supabase.from("questions").insert(row).select("id").single()) as { id: string }).id;
      else unwrap(await supabase.from("questions").update(row).eq("id", id!));
      const used = opts.filter((o) => usedLabels.includes(o.label as typeof LABELS[number]));
      unwrap(await supabase.from("answer_options").upsert(
        used.map((o) => ({ question_id: id, label: o.label, option_text: o.option_text.trim(), image_url: o.image_url, weight: isTkp ? o.weight : o.weight > 0 ? 5 : 0 })),
        { onConflict: "question_id,label" }));
      const unused = LABELS.filter((l) => !usedLabels.includes(l));
      if (unused.length) unwrap(await supabase.from("answer_options").delete().eq("question_id", id!).in("label", unused));
      unwrap(await supabase.from("explanations").upsert({ question_id: id, content: f.explanation.trim(), image_url: f.explanation_image_url }, { onConflict: "question_id" }));
      toast(isNew ? "Soal ditambahkan" : "Soal diperbarui");
      if (isNew) navigate(`/admin/soal/${id}`, { replace: true });
      else reload();
    } catch (e2) {
      const m = errorMessage(e2);
      setErr([/duplicate key.*code/i.test(m) ? "ID soal sudah dipakai. Gunakan ID lain." : m]);
    } finally { setSaving(false); }
  }

  if (loading) return <Loading />;
  if (error) return <ErrorState message={error} onRetry={reload} />;
  if (!data!.banks.length) return <Alert tone="warning">Buat bank soal terlebih dahulu di menu Bank Soal.</Alert>;

  return (
    <div>
      <Link to="/admin/bank-soal" className="mb-4 inline-flex items-center gap-1 text-sm font-semibold text-royal"><ArrowLeft className="h-4 w-4" /> Bank soal</Link>
      <PageHeader title={isNew ? "Tambah soal" : `Ubah soal ${f.code}`}
        actions={<>
          <Button variant="outline" icon={<Eye className="h-4 w-4" />} onClick={() => setPreview(!preview)}>{preview ? "Tutup pratinjau" : "Pratinjau"}</Button>
          <Button icon={<Save className="h-4 w-4" />} onClick={save} loading={saving}>Simpan</Button>
        </>} />
      {err.length > 0 && <Alert tone="error" className="mb-4"><ul className="list-disc pl-5">{err.map((x) => <li key={x}>{x}</li>)}</ul></Alert>}

      <div className={clsx("grid gap-6", preview && "xl:grid-cols-2")}>
        <div className="space-y-6">
          <Card className="grid gap-4 sm:grid-cols-2">
            <Field label="Bank soal" required>
              <Select value={f.bank_id} onChange={(e) => {
                const b = data!.banks.find((x) => x.id === e.target.value);
                setF((s) => ({ ...s, bank_id: e.target.value }));
                if (b && (b.exam_kind === "SKB") !== (f.subtest === "SKB")) changeSubtest(b.exam_kind === "SKB" ? "SKB" : "TWK");
              }}>{data!.banks.map((b) => <option key={b.id} value={b.id}>{b.name} ({b.exam_kind})</option>)}</Select>
            </Field>
            <Field label="ID unik soal" required hint="Contoh: TWK-0031"><Input value={f.code} onChange={(e) => setF({ ...f, code: e.target.value })} /></Field>
            <Field label="Kategori ujian" required>
              <Select value={f.subtest} onChange={(e) => changeSubtest(e.target.value as Subtest)}>
                {bank?.exam_kind === "SKB" ? <option value="SKB">SKB</option> : <><option value="TWK">TWK</option><option value="TIU">TIU</option><option value="TKP">TKP</option></>}
              </Select>
            </Field>
            <Field label="Tingkat kesulitan">
              <Select value={f.difficulty} onChange={(e) => setF({ ...f, difficulty: e.target.value as Difficulty })}>
                <option value="mudah">Mudah</option><option value="sedang">Sedang</option><option value="sulit">Sulit</option>
              </Select>
            </Field>
            <Field label="Materi" required hint={f.subtest !== "SKB" ? "Sesuai kisi-kisi KepmenPANRB 674/2026" : "Isi sesuai materi jabatan"}>
              <Input list="materi-list" value={f.materi} onChange={(e) => setF({ ...f, materi: e.target.value })} />
              <datalist id="materi-list">{materiList.map((m) => <option key={m} value={m} />)}</datalist>
            </Field>
            <Field label="Submateri" required>
              <Input list="sub-list" value={f.submateri} onChange={(e) => setF({ ...f, submateri: e.target.value })} />
              <datalist id="sub-list">{subList.map((m) => <option key={m} value={m} />)}</datalist>
            </Field>
          </Card>

          <Card className="space-y-3">
            <Field label="Pertanyaan" required hint="Mendukung format **tebal**, *miring*, daftar bernomor, dan tabel (Markdown).">
              <Textarea value={f.question_text} onChange={(e) => setF({ ...f, question_text: e.target.value })} className="min-h-[150px]" />
            </Field>
            <ImageInput value={f.image_url} onChange={(v) => setF({ ...f, image_url: v })} folder={f.subtest} label="Unggah gambar soal (figural)" />
            <Input placeholder="…atau tempel URL gambar" value={f.image_url ?? ""} onChange={(e) => setF({ ...f, image_url: e.target.value || null })} />
          </Card>

          <Card className="space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <h2 className="font-bold text-navy">Pilihan jawaban {isTkp ? "& bobot TKP (1–5)" : "& kunci"}</h2>
              {f.subtest === "SKB" && <Toggle checked={f.useE} onChange={(v) => setF({ ...f, useE: v })} label="Gunakan pilihan E" />}
            </div>
            {opts.filter((o) => usedLabels.includes(o.label as typeof LABELS[number])).map((o) => (
              <div key={o.label} className={clsx("rounded-xl border p-3", !isTkp && o.weight > 0 ? "border-emerald-400 bg-emerald-50/50" : "border-slate-200")}>
                <div className="flex items-start gap-3">
                  <span className="mt-2 flex h-8 w-8 shrink-0 items-center justify-center rounded-lg bg-navy text-sm font-bold text-white">{o.label}</span>
                  <div className="flex-1 space-y-2">
                    <Textarea className="min-h-[56px]" value={o.option_text} placeholder={`Teks pilihan ${o.label}`}
                      onChange={(e) => setOpts((s) => s.map((x) => (x.label === o.label ? { ...x, option_text: e.target.value } : x)))} />
                    <ImageInput value={o.image_url} folder={`${f.subtest}/opsi`} label="Gambar pilihan"
                      onChange={(v) => setOpts((s) => s.map((x) => (x.label === o.label ? { ...x, image_url: v } : x)))} />
                  </div>
                  <div className="w-28 shrink-0">
                    {isTkp ? (
                      <Select value={o.weight} onChange={(e) => setOpts((s) => s.map((x) => (x.label === o.label ? { ...x, weight: Number(e.target.value) } : x)))}>
                        <option value={0}>Bobot…</option>{[1, 2, 3, 4, 5].map((w) => <option key={w} value={w}>Bobot {w}</option>)}
                      </Select>
                    ) : (
                      <label className="mt-2 flex items-center gap-2 text-sm font-semibold">
                        <input type="radio" name="kunci" checked={o.weight > 0}
                          onChange={() => setOpts((s) => s.map((x) => ({ ...x, weight: x.label === o.label ? 5 : 0 })))} /> Kunci
                      </label>
                    )}
                  </div>
                </div>
              </div>
            ))}
          </Card>

          <Card className="space-y-3">
            <Field label="Pembahasan" required><Textarea value={f.explanation} onChange={(e) => setF({ ...f, explanation: e.target.value })} className="min-h-[120px]" /></Field>
            <ImageInput value={f.explanation_image_url} onChange={(v) => setF({ ...f, explanation_image_url: v })} folder="pembahasan" label="Gambar pembahasan" />
          </Card>
        </div>

        {preview && (
          <div>
            <Card className="sticky top-6">
              <div className="mb-2 text-xs font-bold uppercase text-slate-400">Pratinjau tampilan peserta</div>
              <Markdown>{f.question_text || "_(pertanyaan kosong)_"}</Markdown>
              <QuestionImage src={f.image_url} alt="Gambar soal" />
              <div className="mt-4 space-y-2">
                {opts.filter((o) => usedLabels.includes(o.label as typeof LABELS[number])).map((o) => (
                  <div key={o.label} className="flex items-start gap-3 rounded-xl border-2 border-slate-200 px-4 py-3">
                    <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg bg-slate-100 text-sm font-bold">{o.label}</span>
                    <span className="pt-1">{o.option_text}{o.image_url && <img src={o.image_url} alt="" className="mt-2 max-h-32" />}</span>
                  </div>
                ))}
              </div>
              {f.explanation && <div className="mt-4 rounded-xl bg-gold-50 p-3 text-sm"><strong>Pembahasan:</strong><Markdown>{f.explanation}</Markdown></div>}
            </Card>
          </div>
        )}
      </div>
    </div>
  );
}
