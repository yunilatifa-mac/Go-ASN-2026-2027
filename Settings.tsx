import { Plus, RotateCcw, Save, Trash2 } from "lucide-react";
import { useEffect, useState } from "react";
import { useToast } from "@/components/Toast";
import { Alert, Badge, Button, Card, ConfirmDialog, ErrorState, Input, Loading, PageHeader, Select, Table, Tabs, Td, Th } from "@/components/ui";
import { NEED_LABELS } from "@/lib/format";
import { errorMessage, supabase } from "@/lib/supabase";
import type { ExamCategory, ExamKind, ExamRule, PassingGrade, ScoreSetting } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";

type TabKey = "nilai" | "durasi" | "passing" | "kategori";

/** Nilai resmi KepmenPANRB 674/2026 – dipakai untuk tombol "kembalikan". */
const OFFICIAL = {
  score: {
    TWK: { question_count: 30, correct_weight: 5, wrong_weight: 0, blank_weight: 0, min_option_weight: 0, max_option_weight: 5, max_score: 150 },
    TIU: { question_count: 35, correct_weight: 5, wrong_weight: 0, blank_weight: 0, min_option_weight: 0, max_option_weight: 5, max_score: 175 },
    TKP: { question_count: 45, correct_weight: 5, wrong_weight: 0, blank_weight: 0, min_option_weight: 1, max_option_weight: 5, max_score: 225 },
    SKB: { question_count: null, correct_weight: 5, wrong_weight: 0, blank_weight: 0, min_option_weight: 0, max_option_weight: 5, max_score: null },
  },
  rules: {
    SKD: { duration_minutes: 100, duration_netra_minutes: 130, tpk_min_score: null, tpk_bonus_percent: null },
    SKB: { duration_minutes: 90, duration_netra_minutes: 120, tpk_min_score: 120, tpk_bonus_percent: 10 },
  },
  passing: {
    umum: { twk_min: 65, tiu_min: 80, tkp_min: 166, total_min: null },
    cum_laude: { twk_min: null, tiu_min: 85, tkp_min: null, total_min: 311 },
    diaspora: { twk_min: null, tiu_min: 85, tkp_min: null, total_min: 311 },
    disabilitas: { twk_min: null, tiu_min: 60, tkp_min: null, total_min: 286 },
    papua: { twk_min: null, tiu_min: 60, tkp_min: null, total_min: 286 },
    olahragawan: { twk_min: null, tiu_min: null, tkp_min: null, total_min: null },
  },
} as const;

const num = (v: string) => (v === "" ? null : Number(v));

export default function SettingsPage() {
  const toast = useToast();
  const [tab, setTab] = useState<TabKey>("nilai");
  const [confirm, setConfirm] = useState<{ title: string; run: () => Promise<void> } | null>(null);
  const [busy, setBusy] = useState(false);
  const { data, loading, error, reload } = useAsync(async () => {
    const [score, rules, passing, cats] = await Promise.all([
      supabase.from("score_settings").select("*").then(unwrap),
      supabase.from("exam_rules").select("*").then(unwrap),
      supabase.from("passing_grade_settings").select("*").then(unwrap),
      supabase.from("exam_categories").select("*").order("sort_order").then(unwrap),
    ]);
    const order = ["TWK", "TIU", "TKP", "SKB"];
    const needOrder = Object.keys(NEED_LABELS);
    return {
      score: (score as ScoreSetting[]).sort((a, b) => order.indexOf(a.subtest) - order.indexOf(b.subtest)),
      rules: rules as ExamRule[],
      passing: (passing as PassingGrade[]).sort((a, b) => needOrder.indexOf(a.need_type) - needOrder.indexOf(b.need_type)),
      cats: cats as ExamCategory[],
    };
  }, []);

  const [score, setScore] = useState<ScoreSetting[]>([]);
  const [rules, setRules] = useState<ExamRule[]>([]);
  const [passing, setPassing] = useState<PassingGrade[]>([]);
  const [cats, setCats] = useState<ExamCategory[]>([]);
  const [newCat, setNewCat] = useState({ code: "", name: "", exam_kind: "SKB" as ExamKind });
  useEffect(() => { if (data) { setScore(data.score); setRules(data.rules); setPassing(data.passing); setCats(data.cats); } }, [data]);

  async function run(fn: () => Promise<void>, ok: string) {
    setBusy(true);
    try { await fn(); toast(ok); setConfirm(null); await reload(); } catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  const ask = (title: string, fn: () => Promise<void>) => setConfirm({ title, run: fn });

  if (loading) return <Loading />;
  if (error) return <ErrorState message={error} onRetry={reload} />;

  return (
    <div>
      <PageHeader title="Pengaturan Ujian" subtitle="Jumlah soal, bobot nilai, durasi, passing grade, dan kategori paket." />
      <Alert tone="warning" className="mb-5">
        Nilai bawaan mengikuti <strong>KepmenPANRB Nomor 674 Tahun 2026</strong>. Ubah hanya bila ada ketentuan resmi baru,
        karena perubahan berlaku untuk penilaian dan validasi paket berikutnya.
      </Alert>
      <Tabs<TabKey> value={tab} onChange={setTab} items={[
        { value: "nilai", label: "Jumlah soal & bobot" }, { value: "durasi", label: "Durasi & SKB" },
        { value: "passing", label: "Passing grade" }, { value: "kategori", label: "Kategori paket" },
      ]} />

      <div className="mt-5">
        {tab === "nilai" && (
          <Card>
            <Table className="shadow-none">
              <thead><tr><Th>Subtes</Th><Th>Jumlah soal</Th><Th>Benar</Th><Th>Salah</Th><Th>Kosong</Th><Th>Bobot opsi min–maks</Th><Th>Nilai maks.</Th><Th>Acuan</Th></tr></thead>
              <tbody>
                {score.map((s, i) => {
                  const upd = (k: keyof ScoreSetting, v: number | null) => setScore((x) => x.map((y, j) => (j === i ? { ...y, [k]: v } : y)));
                  return (
                    <tr key={s.subtest}>
                      <Td className="font-bold">{s.subtest}</Td>
                      <Td><Input type="number" className="!w-20" value={s.question_count ?? ""} disabled={s.subtest === "SKB"} onChange={(e) => upd("question_count", num(e.target.value))} /></Td>
                      <Td><Input type="number" className="!w-16" value={s.correct_weight} onChange={(e) => upd("correct_weight", Number(e.target.value))} /></Td>
                      <Td><Input type="number" className="!w-16" value={s.wrong_weight} onChange={(e) => upd("wrong_weight", Number(e.target.value))} /></Td>
                      <Td><Input type="number" className="!w-16" value={s.blank_weight} onChange={(e) => upd("blank_weight", Number(e.target.value))} /></Td>
                      <Td>{s.subtest === "TKP" ? <div className="flex gap-1"><Input type="number" className="!w-14" value={s.min_option_weight} onChange={(e) => upd("min_option_weight", Number(e.target.value))} />
                        <Input type="number" className="!w-14" value={s.max_option_weight} onChange={(e) => upd("max_option_weight", Number(e.target.value))} /></div> : <span className="text-xs text-slate-400">–</span>}</Td>
                      <Td className="font-semibold">{s.subtest === "SKB" ? "80 soal = 400, 100 soal = 500" : (s.question_count ?? 0) * (s.subtest === "TKP" ? s.max_option_weight : s.correct_weight)}</Td>
                      <Td className="text-xs text-slate-500">{s.regulation_ref}</Td>
                    </tr>
                  );
                })}
              </tbody>
            </Table>
            <div className="mt-4 flex flex-wrap justify-end gap-2">
              <Button variant="outline" icon={<RotateCcw className="h-4 w-4" />} onClick={() => ask("Kembalikan jumlah soal & bobot ke ketentuan resmi?", async () => {
                for (const s of score) unwrap(await supabase.from("score_settings").update(OFFICIAL.score[s.subtest]).eq("subtest", s.subtest));
              })}>Kembalikan ke ketentuan resmi</Button>
              <Button icon={<Save className="h-4 w-4" />} onClick={() => {
                const bad = score.find((s) => s.subtest !== "SKB" && (!s.question_count || s.question_count < 1));
                if (bad) { toast(`Jumlah soal ${bad.subtest} tidak valid`, "error"); return; }
                ask("Simpan perubahan jumlah soal & bobot?", async () => {
                  for (const s of score) {
                    const max = s.subtest === "SKB" ? null : (s.question_count ?? 0) * (s.subtest === "TKP" ? s.max_option_weight : s.correct_weight);
                    unwrap(await supabase.from("score_settings").update({
                      question_count: s.question_count, correct_weight: s.correct_weight, wrong_weight: s.wrong_weight, blank_weight: s.blank_weight,
                      min_option_weight: s.min_option_weight, max_option_weight: s.max_option_weight, max_score: max,
                    }).eq("subtest", s.subtest));
                  }
                });
              }}>Simpan</Button>
            </div>
          </Card>
        )}

        {tab === "durasi" && (
          <Card>
            <Table className="shadow-none">
              <thead><tr><Th>Ujian</Th><Th>Durasi umum (menit)</Th><Th>Durasi netra – kebutuhan disabilitas (menit)</Th><Th>TPK minimal (KDKMP/KNMP)</Th><Th>Tambahan nilai (% nilai maks.)</Th><Th>Acuan</Th></tr></thead>
              <tbody>
                {rules.map((r, i) => {
                  const upd = (k: keyof ExamRule, v: number | null) => setRules((x) => x.map((y, j) => (j === i ? { ...y, [k]: v } : y)));
                  return (
                    <tr key={r.exam_kind}>
                      <Td className="font-bold">{r.exam_kind}</Td>
                      <Td><Input type="number" className="!w-24" value={r.duration_minutes} onChange={(e) => upd("duration_minutes", Number(e.target.value))} /></Td>
                      <Td><Input type="number" className="!w-24" value={r.duration_netra_minutes} onChange={(e) => upd("duration_netra_minutes", Number(e.target.value))} /></Td>
                      <Td>{r.exam_kind === "SKB" ? <Input type="number" className="!w-24" value={r.tpk_min_score ?? ""} onChange={(e) => upd("tpk_min_score", num(e.target.value))} /> : "–"}</Td>
                      <Td>{r.exam_kind === "SKB" ? <Input type="number" className="!w-24" value={r.tpk_bonus_percent ?? ""} onChange={(e) => upd("tpk_bonus_percent", num(e.target.value))} /> : "–"}</Td>
                      <Td className="text-xs text-slate-500">{r.regulation_ref}</Td>
                    </tr>
                  );
                })}
              </tbody>
            </Table>
            <p className="mt-3 text-sm text-slate-500">Durasi di sini menjadi nilai awal saat membuat paket baru. Paket yang sudah ada menyimpan durasinya sendiri.</p>
            <div className="mt-4 flex flex-wrap justify-end gap-2">
              <Button variant="outline" icon={<RotateCcw className="h-4 w-4" />} onClick={() => ask("Kembalikan durasi & ketentuan SKB ke ketentuan resmi?", async () => {
                for (const r of rules) unwrap(await supabase.from("exam_rules").update(OFFICIAL.rules[r.exam_kind]).eq("exam_kind", r.exam_kind));
              })}>Kembalikan ke ketentuan resmi</Button>
              <Button icon={<Save className="h-4 w-4" />} onClick={() => {
                if (rules.some((r) => r.duration_minutes < 1 || r.duration_netra_minutes < 1)) { toast("Durasi minimal 1 menit", "error"); return; }
                ask("Simpan perubahan durasi?", async () => {
                  for (const r of rules) unwrap(await supabase.from("exam_rules").update({
                    duration_minutes: r.duration_minutes, duration_netra_minutes: r.duration_netra_minutes,
                    tpk_min_score: r.tpk_min_score, tpk_bonus_percent: r.tpk_bonus_percent,
                  }).eq("exam_kind", r.exam_kind));
                });
              }}>Simpan</Button>
            </div>
          </Card>
        )}

        {tab === "passing" && (
          <Card>
            <Table className="shadow-none">
              <thead><tr><Th>Jenis kebutuhan</Th><Th>Aturan</Th><Th>TWK min.</Th><Th>TIU min.</Th><Th>TKP min.</Th><Th>Total SKD min.</Th><Th>Acuan</Th></tr></thead>
              <tbody>
                {passing.map((g, i) => {
                  const upd = (k: keyof PassingGrade, v: number | null | string) => setPassing((x) => x.map((y, j) => (j === i ? { ...y, [k]: v } : y)));
                  const disabled = g.rule === "lowest_applicant";
                  return (
                    <tr key={g.need_type}>
                      <Td className="font-semibold">{NEED_LABELS[g.need_type]}</Td>
                      <Td>
                        <Select className="!w-48" value={g.rule} onChange={(e) => upd("rule", e.target.value)}>
                          <option value="per_subtest">Per subtes (TWK, TIU, TKP)</option>
                          <option value="total_and_tiu">Total SKD + TIU</option>
                          <option value="lowest_applicant">Nilai terendah pelamar</option>
                        </Select>
                      </Td>
                      <Td><Input type="number" className="!w-20" disabled={disabled || g.rule === "total_and_tiu"} value={g.twk_min ?? ""} onChange={(e) => upd("twk_min", num(e.target.value))} /></Td>
                      <Td><Input type="number" className="!w-20" disabled={disabled} value={g.tiu_min ?? ""} onChange={(e) => upd("tiu_min", num(e.target.value))} /></Td>
                      <Td><Input type="number" className="!w-20" disabled={disabled || g.rule === "total_and_tiu"} value={g.tkp_min ?? ""} onChange={(e) => upd("tkp_min", num(e.target.value))} /></Td>
                      <Td><Input type="number" className="!w-20" disabled={disabled || g.rule === "per_subtest"} value={g.total_min ?? ""} onChange={(e) => upd("total_min", num(e.target.value))} /></Td>
                      <Td className="text-xs text-slate-500">{g.regulation_ref}</Td>
                    </tr>
                  );
                })}
              </tbody>
            </Table>
            <p className="mt-3 text-sm text-slate-500">Status memenuhi ambang batas bukan berarti otomatis lulus seleksi administrasi, SKB, atau seleksi akhir.</p>
            <div className="mt-4 flex flex-wrap justify-end gap-2">
              <Button variant="outline" icon={<RotateCcw className="h-4 w-4" />} onClick={() => ask("Kembalikan passing grade ke ketentuan resmi?", async () => {
                for (const g of passing) unwrap(await supabase.from("passing_grade_settings").update({
                  ...OFFICIAL.passing[g.need_type], rule: g.need_type === "umum" ? "per_subtest" : g.need_type === "olahragawan" ? "lowest_applicant" : "total_and_tiu",
                }).eq("need_type", g.need_type));
              })}>Kembalikan ke ketentuan resmi</Button>
              <Button icon={<Save className="h-4 w-4" />} onClick={() => {
                const bad = passing.find((g) => (g.rule === "per_subtest" && (g.twk_min === null || g.tiu_min === null || g.tkp_min === null))
                  || (g.rule === "total_and_tiu" && (g.total_min === null || g.tiu_min === null)));
                if (bad) { toast(`Lengkapi nilai minimal untuk ${NEED_LABELS[bad.need_type]}`, "error"); return; }
                ask("Simpan perubahan passing grade?", async () => {
                  for (const g of passing) unwrap(await supabase.from("passing_grade_settings").update({
                    rule: g.rule, twk_min: g.twk_min, tiu_min: g.tiu_min, tkp_min: g.tkp_min, total_min: g.total_min,
                  }).eq("need_type", g.need_type));
                });
              }}>Simpan</Button>
            </div>
          </Card>
        )}

        {tab === "kategori" && (
          <Card>
            <p className="mb-4 text-sm text-slate-500">Kategori dipakai untuk mengelompokkan paket dan bank soal, misalnya formasi SKB. Jenis kebutuhan (umum/khusus) diatur pada tab Passing grade.</p>
            <Table className="shadow-none">
              <thead><tr><Th>Kode</Th><Th>Nama</Th><Th>Jenis</Th><Th>Keterangan</Th><Th /></tr></thead>
              <tbody>
                {cats.map((c, i) => (
                  <tr key={c.id}>
                    <Td className="font-mono text-xs">{c.code}</Td>
                    <Td><Input value={c.name} onChange={(e) => setCats((x) => x.map((y, j) => (j === i ? { ...y, name: e.target.value } : y)))}
                      onBlur={() => run(async () => { unwrap(await supabase.from("exam_categories").update({ name: c.name }).eq("id", c.id)); }, "Kategori disimpan")} /></Td>
                    <Td><Badge tone={c.exam_kind === "SKD" ? "blue" : "green"}>{c.exam_kind}</Badge></Td>
                    <Td className="text-xs text-slate-500">{c.description}</Td>
                    <Td>{c.code !== "SKD" && <Button size="sm" variant="ghost" className="text-red-600" onClick={() => ask(`Hapus kategori ${c.name}?`, async () => {
                      unwrap(await supabase.from("exam_categories").delete().eq("id", c.id));
                    })}><Trash2 className="h-4 w-4" /></Button>}</Td>
                  </tr>
                ))}
                <tr>
                  <Td><Input placeholder="SKB_HUKUM" value={newCat.code} onChange={(e) => setNewCat({ ...newCat, code: e.target.value.toUpperCase().replace(/[^A-Z0-9_]/g, "") })} /></Td>
                  <Td><Input placeholder="SKB Analis Hukum" value={newCat.name} onChange={(e) => setNewCat({ ...newCat, name: e.target.value })} /></Td>
                  <Td><Select value={newCat.exam_kind} onChange={(e) => setNewCat({ ...newCat, exam_kind: e.target.value as ExamKind })}><option>SKB</option><option>SKD</option></Select></Td>
                  <Td colSpan={2}><Button size="sm" icon={<Plus className="h-4 w-4" />} disabled={newCat.code.length < 2 || newCat.name.trim().length < 3 || busy}
                    onClick={() => run(async () => {
                      unwrap(await supabase.from("exam_categories").insert({ ...newCat, name: newCat.name.trim(), sort_order: cats.length + 1 }));
                      setNewCat({ code: "", name: "", exam_kind: "SKB" });
                    }, "Kategori ditambahkan")}>Tambah</Button></Td>
                </tr>
              </tbody>
            </Table>
          </Card>
        )}
      </div>

      <ConfirmDialog open={!!confirm} title={confirm?.title ?? ""} loading={busy}
        message="Perubahan dicatat dan langsung berlaku untuk penilaian berikutnya. Hasil ujian yang sudah tersimpan tidak berubah."
        onClose={() => setConfirm(null)} onConfirm={() => confirm && run(confirm.run, "Pengaturan disimpan")} />
    </div>
  );
}
