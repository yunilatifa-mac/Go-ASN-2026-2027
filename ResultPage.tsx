import clsx from "clsx";
import { ArrowLeft, CheckCircle2, CircleSlash, Lightbulb, Printer, XCircle } from "lucide-react";
import { useMemo, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { CompetencyChart, ScoreRing, SubtestCompareChart } from "@/components/charts";
import { Markdown, QuestionImage } from "@/components/Markdown";
import { Alert, Badge, Button, Card, ErrorState, Loading, PageHeader, ProgressBar, Table, Tabs, Td, Th } from "@/components/ui";
import { useAuth } from "@/context/AuthContext";
import { aggregateCompetency, recommendations } from "@/lib/analysis";
import { evaluateClient, fmtDateTime, NEED_LABELS, passingSummary, pct, SUBTEST_LABELS } from "@/lib/format";
import { rpc } from "@/lib/supabase";
import type { ResultReview, ReviewQuestion, Subtest } from "@/lib/types";
import { useAsync } from "@/lib/useAsync";

export function PassBadge({ passed, compact }: { passed: boolean | null | undefined; compact?: boolean }) {
  if (passed === true) return <Badge tone="green"><CheckCircle2 className="h-3.5 w-3.5" />{compact ? "Memenuhi" : "Memenuhi ambang batas"}</Badge>;
  if (passed === false) return <Badge tone="red"><XCircle className="h-3.5 w-3.5" />{compact ? "Belum memenuhi" : "Belum memenuhi ambang batas"}</Badge>;
  return <Badge tone="slate"><CircleSlash className="h-3.5 w-3.5" />{compact ? "Tanpa ambang" : "Tidak dinilai ambang batas"}</Badge>;
}

type ReviewFilter = "semua" | "benar" | "salah" | "kosong" | "ragu";

function questionStatus(q: ReviewQuestion): "benar" | "salah" | "kosong" | "tkp" {
  if (!q.chosen_option_id) return "kosong";
  if (q.subtest === "TKP") return "tkp";
  const max = Math.max(...q.options.map((o) => o.weight));
  const chosen = q.options.find((o) => o.id === q.chosen_option_id);
  return chosen && chosen.weight > 0 && chosen.weight === max ? "benar" : "salah";
}

export default function ResultPage() {
  const { resultId = "" } = useParams();
  const { account } = useAuth();
  const [filter, setFilter] = useState<ReviewFilter>("semua");
  const [subtest, setSubtest] = useState<Subtest | "ALL">("ALL");
  const { data, loading, error, reload } = useAsync(() => rpc<ResultReview>("get_result_review", { p_result_id: resultId }), [resultId]);

  const filtered = useMemo(() => (data?.review ?? []).filter((q) => {
    if (subtest !== "ALL" && q.subtest !== subtest) return false;
    const st = questionStatus(q);
    if (filter === "semua") return true;
    if (filter === "ragu") return q.is_doubtful;
    if (filter === "kosong") return st === "kosong";
    if (filter === "benar") return st === "benar" || (st === "tkp" && q.options.find((o) => o.id === q.chosen_option_id)?.weight === 5);
    return st === "salah" || (st === "tkp" && (q.options.find((o) => o.id === q.chosen_option_id)?.weight ?? 0) < 5);
  }), [data, filter, subtest]);

  if (loading) return <Loading label="Memuat hasil ujian…" />;
  if (error) return <ErrorState message={error} onRetry={reload} />;
  const { result: r, package: pkg, participant, session, passing } = data!;
  const isSkd = r.exam_kind === "SKD";
  const comp = aggregateCompetency([r]);
  const recs = recommendations(comp, 4);
  const pkgGrade = passing.find((g) => g.need_type === r.need_type);
  const umum = passing.find((g) => g.need_type === "umum");
  const subtestGrade = pkgGrade?.rule === "per_subtest" ? pkgGrade : umum;
  const backTo = account?.role === "peserta" ? "/peserta/riwayat" : account?.role === "guru" ? "/guru/peserta" : "/admin/hasil";
  const subtests = (["TWK", "TIU", "TKP"] as const).filter((s) => r[`score_${s.toLowerCase()}` as "score_twk"] !== null);
  const maxOf = { TWK: 150, TIU: 175, TKP: 225 } as const;
  const subMax = (s: "TWK" | "TIU" | "TKP") =>
    r.mode === "simulasi" ? maxOf[s] : (comp.filter((c) => c.subtest === s).reduce((a, c) => a + c.max, 0) || maxOf[s]);

  return (
    <div>
      <div className="no-print mb-4 flex items-center justify-between">
        <Link to={backTo} className="inline-flex items-center gap-1 text-sm font-semibold text-royal"><ArrowLeft className="h-4 w-4" /> Kembali</Link>
        <Button variant="outline" size="sm" icon={<Printer className="h-4 w-4" />} onClick={() => window.print()}>Cetak / PDF</Button>
      </div>
      <PageHeader title="Hasil Simulasi" subtitle={`${pkg.title} · selesai ${fmtDateTime(session.finished_at)}${session.finish_reason === "waktu_habis" ? " (waktu habis)" : ""}`} />

      <Card className="grid gap-6 md:grid-cols-[auto_1fr]">
        <div className="flex justify-center"><ScoreRing value={r.total_score} max={r.max_score} /></div>
        <div>
          <div className="flex flex-wrap items-center gap-2">
            <h2 className="text-xl font-bold text-navy">{participant.full_name}</h2>
            {participant.participant_number && <Badge tone="navy">No. {participant.participant_number}</Badge>}
            {participant.study_group && <Badge tone="slate">{participant.study_group}</Badge>}
          </div>
          <div className="mt-3 grid grid-cols-2 gap-3 text-sm sm:grid-cols-4">
            <div><div className="text-xs text-slate-500">Total nilai</div><div className="text-lg font-bold">{r.total_score} / {r.max_score}</div></div>
            <div><div className="text-xs text-slate-500">Capaian</div><div className="text-lg font-bold">{pct(r.total_score, r.max_score)}%</div></div>
            <div><div className="text-xs text-slate-500">Soal dijawab</div><div className="text-lg font-bold">{r.answered_count} / {r.question_count}</div></div>
            <div><div className="text-xs text-slate-500">Soal kosong</div><div className="text-lg font-bold">{r.blank_count}</div></div>
          </div>
          <div className="mt-4 flex flex-wrap items-center gap-2">
            <PassBadge passed={r.passed} />
            {isSkd && r.mode === "simulasi" && <span className="text-sm text-slate-500">Kategori: {NEED_LABELS[r.need_type]}</span>}
          </div>
          {r.pass_detail?.note && r.passed === null && <p className="mt-2 text-sm text-slate-500">{r.pass_detail.note}</p>}
          {isSkd && r.mode === "simulasi" && (
            <p className="mt-3 text-xs text-slate-500">
              Status ambang batas pada simulasi ini bukan berarti otomatis lulus seleksi administrasi, SKB, atau seleksi akhir.
            </p>
          )}
        </div>
      </Card>

      {isSkd ? (
        <div className="mt-6 grid gap-4 md:grid-cols-3">
          {subtests.map((s) => {
            const v = r[`score_${s.toLowerCase()}` as "score_twk"] ?? 0;
            const marker = r.mode === "simulasi" ? (subtestGrade?.[`${s.toLowerCase()}_min` as "twk_min"] ?? null) : null;
            return (
              <Card key={s}>
                <div className="flex items-center justify-between">
                  <div>
                    <div className="text-xs font-semibold text-slate-500">{SUBTEST_LABELS[s]}</div>
                    <div className="text-2xl font-extrabold text-navy">{v}<span className="text-sm font-medium text-slate-400"> / {subMax(s)}</span></div>
                  </div>
                  {marker !== null && <Badge tone={v >= marker ? "green" : "red"}>min. {marker}</Badge>}
                </div>
                <div className="mt-3"><ProgressBar value={v} max={subMax(s)} tone={s === "TKP" ? "gold" : s === "TIU" ? "navy" : "blue"} marker={marker} /></div>
                <div className="mt-2 text-xs text-slate-500">{pct(v, subMax(s))}% dari nilai maksimal</div>
              </Card>
            );
          })}
        </div>
      ) : (
        <div className="mt-6 grid gap-4 md:grid-cols-3">
          <Card><div className="text-xs text-slate-500">Nilai SKB murni</div><div className="text-2xl font-bold">{r.score_skb_raw}</div></Card>
          <Card><div className="text-xs text-slate-500">Penambahan nilai TPK (KDKMP/KNMP)</div><div className="text-2xl font-bold">+{r.score_skb_bonus ?? 0}</div>
            <div className="text-xs text-slate-500">{r.pass_detail?.tpk_bonus?.applied ? `TPK ${r.pass_detail.tpk_bonus.tpk_score} ≥ ${r.pass_detail.tpk_bonus.tpk_min}: +10% nilai maksimal` : "Tidak diterapkan"}</div></Card>
          <Card><div className="text-xs text-slate-500">Nilai akhir SKB (maks. {r.max_score})</div><div className="text-2xl font-bold text-royal">{r.total_score}</div></Card>
        </div>
      )}

      {isSkd && r.mode === "simulasi" && (
        <div className="mt-6 grid items-start gap-6 lg:grid-cols-2">
          <Card>
            <h3 className="font-bold text-navy">Ambang batas kategori paket ({pkgGrade?.label})</h3>
            <p className="mb-3 text-xs text-slate-500">{pkgGrade?.regulation_ref}</p>
            {r.pass_detail?.items && r.pass_detail.items.length > 0 ? (
              <ul className="space-y-3">
                {r.pass_detail.items.map((it) => (
                  <li key={it.key}>
                    <div className="mb-1 flex justify-between text-sm"><span>{it.label}</span><span className={clsx("font-bold", it.ok ? "text-emerald-600" : "text-red-600")}>{it.value} / min. {it.required}</span></div>
                    <ProgressBar value={it.value} max={it.key === "TOTAL" ? 550 : maxOf[it.key as "TWK"] ?? 550} tone={it.ok ? "green" : "red"} marker={it.required} />
                  </li>
                ))}
              </ul>
            ) : <p className="text-sm text-slate-500">{r.pass_detail?.note}</p>}
          </Card>
          <Card>
            <h3 className="mb-3 font-bold text-navy">Passing grade setiap kategori</h3>
            <Table className="shadow-none" compact>
              <thead><tr><Th>Kategori</Th><Th>Ketentuan</Th><Th>Status</Th></tr></thead>
              <tbody>
                {passing.map((g) => {
                  const ok = evaluateClient(g, r.score_twk ?? 0, r.score_tiu ?? 0, r.score_tkp ?? 0);
                  return (
                    <tr key={g.need_type} className={g.need_type === r.need_type ? "bg-royal-50/60" : ""}>
                      <Td className="font-semibold">{NEED_LABELS[g.need_type]}</Td>
                      <Td className="text-xs">{passingSummary(g)}</Td>
                      <Td><PassBadge passed={ok} compact /></Td>
                    </tr>
                  );
                })}
              </tbody>
            </Table>
            <p className="mt-2 text-xs text-slate-500">Acuan: KepmenPANRB Nomor 674 Tahun 2026, Lampiran II.</p>
          </Card>
        </div>
      )}

      <div className="mt-6 grid items-start gap-6 lg:grid-cols-2">
        {isSkd && subtests.length > 0 && (
          <Card>
            <h3 className="mb-2 font-bold text-navy">Perbandingan TWK, TIU, TKP</h3>
            <SubtestCompareChart items={subtests.map((s) => ({
              subtest: s, value: r[`score_${s.toLowerCase()}` as "score_twk"] ?? 0, max: subMax(s),
              passing: r.mode === "simulasi" ? umum?.[`${s.toLowerCase()}_min` as "twk_min"] : null,
            }))} />
          </Card>
        )}
        <Card className={clsx(!(isSkd && subtests.length) && "lg:col-span-2")}>
          <h3 className="mb-2 font-bold text-navy">Analisis per kompetensi</h3>
          <CompetencyChart items={comp} />
        </Card>
      </div>

      <Card className="mt-6">
        <h3 className="flex items-center gap-2 font-bold text-navy"><Lightbulb className="h-5 w-5 text-gold" /> Rekomendasi latihan berikutnya</h3>
        {recs.length === 0 ? <p className="mt-2 text-sm text-slate-600">Capaian Anda sudah baik di semua materi (≥ 80%). Pertahankan dengan simulasi rutin.</p> : (
          <ul className="mt-3 grid gap-3 md:grid-cols-2">
            {recs.map((c) => (
              <li key={c.subtest + c.materi} className="rounded-xl bg-slate-50 p-3">
                <div className="flex items-center justify-between"><span className="font-semibold">{c.materi} <span className="text-xs text-slate-400">({c.subtest})</span></span><Badge tone={c.percent < 60 ? "red" : "amber"}>{c.percent}%</Badge></div>
                <p className="mt-1 text-sm text-slate-600">{c.tip}</p>
              </li>
            ))}
          </ul>
        )}
      </Card>

      <div className="mt-8">
        <h2 className="mb-3 text-xl font-bold text-navy">Pembahasan soal</h2>
        {!data!.review ? (
          <Alert tone="info">Pembahasan untuk paket ini tidak ditampilkan kepada peserta.</Alert>
        ) : (
          <>
            <div className="no-print mb-4 flex flex-wrap gap-3">
              <Tabs<ReviewFilter> value={filter} onChange={setFilter} items={[
                { value: "semua", label: "Semua" }, { value: "benar", label: "Benar / skor 5" }, { value: "salah", label: "Salah / skor < 5" },
                { value: "kosong", label: "Kosong" }, { value: "ragu", label: "Ragu-ragu" },
              ]} />
              {isSkd && (
                <Tabs<Subtest | "ALL"> value={subtest} onChange={setSubtest} items={[
                  { value: "ALL", label: "Semua subtes" }, ...subtests.map((s) => ({ value: s as Subtest, label: s })),
                ]} />
              )}
            </div>
            <div className="space-y-4">
              {filtered.length === 0 && <p className="text-sm text-slate-500">Tidak ada soal pada filter ini.</p>}
              {filtered.map((q) => <ReviewCard key={q.id} q={q} />)}
            </div>
          </>
        )}
      </div>
    </div>
  );
}

function ReviewCard({ q }: { q: ReviewQuestion }) {
  const st = questionStatus(q);
  const chosen = q.options.find((o) => o.id === q.chosen_option_id);
  return (
    <Card className="break-inside-avoid">
      <div className="mb-3 flex flex-wrap items-center gap-2">
        <span className="rounded-lg bg-navy px-2.5 py-0.5 text-sm font-bold text-white">{q.number}</span>
        <Badge tone="blue">{q.subtest}</Badge>
        <span className="text-xs text-slate-500">{q.materi} · {q.submateri}</span>
        {st === "benar" && <Badge tone="green">Benar +5</Badge>}
        {st === "salah" && <Badge tone="red">Salah 0</Badge>}
        {st === "kosong" && <Badge tone="slate">Tidak dijawab 0</Badge>}
        {st === "tkp" && <Badge tone={chosen?.weight === 5 ? "green" : "amber"}>Skor {chosen?.weight}</Badge>}
        {q.is_doubtful && <Badge tone="gold">Ragu-ragu</Badge>}
      </div>
      <Markdown>{q.question_text}</Markdown>
      <QuestionImage src={q.image_url} alt={`Gambar soal ${q.number}`} />
      <ul className="mt-3 space-y-1.5">
        {q.options.map((o) => {
          const isChosen = o.id === q.chosen_option_id;
          const isKey = q.subtest !== "TKP" && o.weight > 0;
          return (
            <li key={o.id} className={clsx("flex items-start gap-2 rounded-lg border px-3 py-2 text-sm",
              isKey ? "border-emerald-300 bg-emerald-50" : isChosen ? "border-red-300 bg-red-50" : "border-slate-200",
              q.subtest === "TKP" && isChosen && "border-royal bg-royal-50")}>
              <span className="font-bold">{o.label}.</span>
              <span className="flex-1">{o.option_text}{o.image_url && <img src={o.image_url} alt="" className="mt-1 max-h-32" />}</span>
              {q.subtest === "TKP" && <Badge tone={o.weight === 5 ? "green" : "slate"}>Skor {o.weight}</Badge>}
              {isKey && <Badge tone="green">Kunci</Badge>}
              {isChosen && <Badge tone="navy">Jawaban Anda</Badge>}
            </li>
          );
        })}
      </ul>
      {(q.explanation || q.explanation_image_url) && (
        <div className="mt-3 rounded-xl bg-gold-50 p-3 text-sm">
          <div className="mb-1 font-bold text-gold-700">Pembahasan</div>
          <Markdown className="text-sm">{q.explanation}</Markdown>
          <QuestionImage src={q.explanation_image_url} alt="Gambar pembahasan" />
        </div>
      )}
    </Card>
  );
}
