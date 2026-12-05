import clsx from "clsx";
import { ArrowLeft, BookOpenCheck, CheckCircle2, CircleSlash, Lightbulb, PartyPopper, Printer, Target, XCircle } from "lucide-react";
import { useMemo, useState } from "react";
import { Link, useParams, useSearchParams } from "react-router-dom";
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
type ResultView = "ringkasan" | "analisis" | "pembahasan";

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
  const [params, setParams] = useSearchParams();
  const view = (params.get("tab") as ResultView) || "ringkasan";
  const justFinished = params.get("selesai") === "1";
  const setView = (v: ResultView) => {
    const next = new URLSearchParams(params);
    next.set("tab", v);
    next.delete("selesai");
    setParams(next, { replace: true });
    window.scrollTo({ top: 0, behavior: "smooth" });
  };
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

      {justFinished && (
        <Alert tone="success" className="no-print mt-4 flex flex-wrap items-center justify-between gap-3">
          <span className="flex items-center gap-2 font-semibold"><PartyPopper className="h-5 w-5" /> Ujian selesai dan nilai sudah dihitung. Pelajari pembahasan dan analisis kemampuan Anda.</span>
          <span className="flex gap-2">
            <Button size="sm" variant="outline" icon={<Target className="h-4 w-4" />} onClick={() => setView("analisis")}>Analisis kemampuan</Button>
            <Button size="sm" icon={<BookOpenCheck className="h-4 w-4" />} onClick={() => setView("pembahasan")}>Lihat pembahasan</Button>
          </span>
        </Alert>
      )}

      <div className="no-print sticky top-0 z-20 -mx-1 mt-6 bg-canvas/95 px-1 py-2 backdrop-blur lg:top-0">
        <Tabs<ResultView> value={view} onChange={setView} items={[
          { value: "ringkasan", label: "Ringkasan nilai" },
          { value: "analisis", label: "Analisis kemampuan" },
          { value: "pembahasan", label: `Pembahasan soal${data!.review ? ` (${data!.review.length})` : ""}` },
        ]} />
      </div>

      {view === "ringkasan" && (<>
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
          <h3 className="mb-2 font-bold text-navy">Capaian per materi</h3>
          <CompetencyChart items={comp} />
        </Card>
      </div>
      <div className="no-print mt-6 flex flex-wrap justify-center gap-3">
        <Button variant="outline" icon={<Target className="h-4 w-4" />} onClick={() => setView("analisis")}>Lanjut ke analisis kemampuan</Button>
        <Button icon={<BookOpenCheck className="h-4 w-4" />} onClick={() => setView("pembahasan")}>Lihat pembahasan soal</Button>
      </div>
      </>)}

      {view === "analisis" && (<>
      <AbilityAnalysis review={data!.review} comp={comp} />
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
      <div className="no-print mt-6 flex justify-center">
        <Button icon={<BookOpenCheck className="h-4 w-4" />} onClick={() => setView("pembahasan")}>Pelajari pembahasan soal</Button>
      </div>
      </>)}

      {view === "pembahasan" && (
      <div className="mt-4">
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
            <NumberGrid review={data!.review} onJump={(n) => {
              setFilter("semua"); setSubtest("ALL");
              setTimeout(() => document.getElementById(`soal-${n}`)?.scrollIntoView({ behavior: "smooth", block: "start" }), 50);
            }} />
            <div className="space-y-4">
              {filtered.length === 0 && <p className="text-sm text-slate-500">Tidak ada soal pada filter ini.</p>}
              {filtered.map((q) => <ReviewCard key={q.id} q={q} />)}
            </div>
          </>
        )}
      </div>
      )}
    </div>
  );
}

const LEVELS = [
  { min: 80, label: "Sangat baik", tone: "green" as const, text: "Sudah dikuasai. Pertahankan dengan latihan rutin." },
  { min: 65, label: "Baik", tone: "blue" as const, text: "Sudah cukup kuat. Latih soal yang lebih sulit." },
  { min: 50, label: "Cukup", tone: "amber" as const, text: "Masih perlu penguatan. Pelajari pembahasan soal yang salah." },
  { min: -1, label: "Perlu latihan", tone: "red" as const, text: "Prioritas belajar. Ulangi konsep dasarnya lalu kerjakan latihan." },
];
const levelOf = (p: number) => LEVELS.find((l) => p >= l.min)!;

interface AbilityRow { subtest: Subtest; materi: string; submateri: string; n: number; correct: number; score: number; max: number; pct: number }

/** Analisis kemampuan rinci sampai submateri, dihitung dari jawaban dan kunci. */
function AbilityAnalysis({ review, comp }: { review: ReviewQuestion[] | null; comp: ReturnType<typeof aggregateCompetency> }) {
  const rows = useMemo<AbilityRow[]>(() => {
    if (!review) return [];
    const map = new Map<string, AbilityRow>();
    for (const q of review) {
      const key = `${q.subtest}|${q.materi}|${q.submateri}`;
      const row = map.get(key) ?? { subtest: q.subtest, materi: q.materi, submateri: q.submateri, n: 0, correct: 0, score: 0, max: 0, pct: 0 };
      const chosen = q.options.find((o) => o.id === q.chosen_option_id);
      const st = questionStatus(q);
      row.n += 1;
      row.max += 5;
      if (q.subtest === "TKP") row.score += chosen?.weight ?? 0;
      else if (st === "benar") { row.score += 5; row.correct += 1; }
      map.set(key, row);
    }
    const order: Subtest[] = ["TWK", "TIU", "TKP", "SKB"];
    return [...map.values()].map((x) => ({ ...x, pct: x.max ? Math.round((x.score / x.max) * 100) : 0 }))
      .sort((a, b) => order.indexOf(a.subtest) - order.indexOf(b.subtest) || a.materi.localeCompare(b.materi) || a.submateri.localeCompare(b.submateri));
  }, [review]);

  if (!review) {
    return (
      <Card className="mt-4">
        <h3 className="mb-2 font-bold text-navy">Analisis kemampuan per materi</h3>
        <CompetencyChart items={comp} />
      </Card>
    );
  }

  const bySubtest = (["TWK", "TIU", "TKP", "SKB"] as Subtest[]).map((s) => {
    const rs = rows.filter((x) => x.subtest === s);
    const score = rs.reduce((a, x) => a + x.score, 0), max = rs.reduce((a, x) => a + x.max, 0);
    return { s, rs, pct: max ? Math.round((score / max) * 100) : 0, n: rs.reduce((a, x) => a + x.n, 0), correct: rs.reduce((a, x) => a + x.correct, 0), score };
  }).filter((x) => x.rs.length);
  const ranked = [...rows].sort((a, b) => b.pct - a.pct || b.n - a.n);
  const strong = ranked.filter((x) => x.pct >= 65).slice(0, 4);
  const weak = [...ranked].reverse().filter((x) => x.pct < 65).slice(0, 4);

  return (
    <div className="mt-4 space-y-6">
      <div className="grid gap-4 md:grid-cols-3">
        {bySubtest.map((b) => {
          const lv = levelOf(b.pct);
          return (
            <Card key={b.s}>
              <div className="flex items-center justify-between">
                <span className="text-xs font-semibold text-slate-500">{SUBTEST_LABELS[b.s]}</span>
                <Badge tone={lv.tone}>{lv.label}</Badge>
              </div>
              <div className="mt-1 text-2xl font-extrabold text-navy">{b.pct}%</div>
              <div className="text-xs text-slate-500">
                {b.s === "TKP" ? `Rata-rata skor ${(b.score / Math.max(1, b.n)).toFixed(1)} dari 5 per soal` : `${b.correct} benar dari ${b.n} soal`}
              </div>
              <div className="mt-3"><ProgressBar value={b.pct} max={100} tone={lv.tone === "green" ? "green" : lv.tone === "red" ? "red" : lv.tone === "amber" ? "gold" : "blue"} /></div>
              <p className="mt-2 text-xs text-slate-600">{lv.text}</p>
            </Card>
          );
        })}
      </div>

      <div className="grid items-start gap-6 lg:grid-cols-2">
        <Card>
          <h3 className="flex items-center gap-2 font-bold text-navy"><CheckCircle2 className="h-5 w-5 text-emerald-600" /> Kekuatan Anda</h3>
          {strong.length === 0 ? <p className="mt-2 text-sm text-slate-500">Belum ada submateri dengan capaian ≥ 65%. Terus berlatih!</p> : (
            <ul className="mt-3 space-y-2">{strong.map((x) => (
              <li key={x.subtest + x.submateri} className="flex items-center justify-between gap-2 text-sm">
                <span>{x.submateri} <span className="text-xs text-slate-400">({x.subtest} · {x.materi})</span></span><Badge tone="green">{x.pct}%</Badge>
              </li>))}</ul>
          )}
        </Card>
        <Card>
          <h3 className="flex items-center gap-2 font-bold text-navy"><Target className="h-5 w-5 text-red-600" /> Perlu ditingkatkan</h3>
          {weak.length === 0 ? <p className="mt-2 text-sm text-slate-500">Semua submateri sudah di atas 65%. Hebat!</p> : (
            <ul className="mt-3 space-y-2">{weak.map((x) => (
              <li key={x.subtest + x.submateri} className="flex items-center justify-between gap-2 text-sm">
                <span>{x.submateri} <span className="text-xs text-slate-400">({x.subtest} · {x.materi})</span></span><Badge tone={levelOf(x.pct).tone}>{x.pct}%</Badge>
              </li>))}</ul>
          )}
        </Card>
      </div>

      <Card>
        <h3 className="mb-1 font-bold text-navy">Rincian kemampuan per submateri</h3>
        <p className="mb-3 text-xs text-slate-500">Level: Sangat baik ≥ 80% · Baik 65–79% · Cukup 50–64% · Perlu latihan &lt; 50%.</p>
        <Table className="shadow-none">
          <thead><tr><Th>Subtes</Th><Th>Materi</Th><Th>Submateri</Th><Th>Soal</Th><Th>Hasil</Th><Th>Capaian</Th><Th>Level</Th></tr></thead>
          <tbody>
            {rows.map((x) => {
              const lv = levelOf(x.pct);
              return (
                <tr key={x.subtest + x.materi + x.submateri}>
                  <Td><Badge tone="blue">{x.subtest}</Badge></Td>
                  <Td className="text-xs">{x.materi}</Td>
                  <Td className="text-sm font-semibold">{x.submateri}</Td>
                  <Td>{x.n}</Td>
                  <Td className="text-xs">{x.subtest === "TKP" ? `skor ${x.score}/${x.max}` : `${x.correct} benar`}</Td>
                  <Td className="w-40"><div className="flex items-center gap-2"><div className="flex-1"><ProgressBar value={x.pct} max={100} tone={lv.tone === "green" ? "green" : lv.tone === "red" ? "red" : lv.tone === "amber" ? "gold" : "blue"} /></div><span className="w-10 text-right text-xs font-bold">{x.pct}%</span></div></Td>
                  <Td><Badge tone={lv.tone}>{lv.label}</Badge></Td>
                </tr>
              );
            })}
          </tbody>
        </Table>
      </Card>

      <Card>
        <h3 className="mb-2 font-bold text-navy">Capaian per materi</h3>
        <CompetencyChart items={comp} />
      </Card>
    </div>
  );
}

/** Kotak nomor soal berwarna untuk melompat ke pembahasan. */
function NumberGrid({ review, onJump }: { review: ReviewQuestion[]; onJump: (n: number) => void }) {
  return (
    <Card className="no-print mb-4">
      <div className="mb-2 flex flex-wrap items-center justify-between gap-2">
        <span className="text-sm font-bold text-navy">Lompat ke soal</span>
        <span className="flex flex-wrap gap-3 text-[11px] text-slate-500">
          <span className="flex items-center gap-1"><span className="h-3 w-3 rounded bg-emerald-500" /> Benar / skor 5</span>
          <span className="flex items-center gap-1"><span className="h-3 w-3 rounded bg-gold" /> TKP skor 1–4</span>
          <span className="flex items-center gap-1"><span className="h-3 w-3 rounded bg-red-500" /> Salah</span>
          <span className="flex items-center gap-1"><span className="h-3 w-3 rounded border border-slate-300 bg-white" /> Kosong</span>
        </span>
      </div>
      <div className="grid grid-cols-10 gap-1.5 sm:grid-cols-[repeat(20,minmax(0,1fr))]">
        {review.map((q) => {
          const st = questionStatus(q);
          const w = q.options.find((o) => o.id === q.chosen_option_id)?.weight;
          return (
            <button key={q.id} onClick={() => onJump(q.number)} title={`Soal ${q.number} (${q.subtest})`}
              className={clsx("h-8 rounded-md text-xs font-bold transition hover:scale-105",
                st === "benar" || (st === "tkp" && w === 5) ? "bg-emerald-500 text-white"
                  : st === "tkp" ? "bg-gold text-navy"
                  : st === "salah" ? "bg-red-500 text-white" : "border border-slate-300 bg-white text-slate-500")}>
              {q.number}
            </button>
          );
        })}
      </div>
    </Card>
  );
}

function ReviewCard({ q }: { q: ReviewQuestion }) {
  const st = questionStatus(q);
  const chosen = q.options.find((o) => o.id === q.chosen_option_id);
  return (
    <Card className="break-inside-avoid scroll-mt-24" id={`soal-${q.number}`}>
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
