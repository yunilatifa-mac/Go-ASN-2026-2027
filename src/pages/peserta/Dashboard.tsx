import { Award, BarChart3, ClipboardCheck, Crosshair, Medal, Target, TrendingUp } from "lucide-react";
import { Link } from "react-router-dom";
import { CompetencyChart, ScoreTrendChart, SubtestCompareChart } from "@/components/charts";
import { Badge, Button, Card, EmptyState, ErrorState, Loading, PageHeader, StatCard } from "@/components/ui";
import { useAuth } from "@/context/AuthContext";
import { aggregateCompetency, recommendations, strongestWeakest } from "@/lib/analysis";
import { fmtDate, fmtDateTime, fmtNum } from "@/lib/format";
import { rpc, supabase } from "@/lib/supabase";
import type { ExamResult, LeaderboardRow, PassingGrade } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";
import { PassBadge } from "@/pages/shared/ResultPage";

type ResultRow = ExamResult & { exam_packages: { title: string } | null };
type TargetRow = { target_instansi: string | null; target_formasi: string | null; target_updated_at: string | null; skb_jabatan: { nama: string } | null };

export default function PesertaDashboard() {
  const { account } = useAuth();
  const { data, loading, error, reload } = useAsync(async () => {
    const [results, ranking, passing, target] = await Promise.all([
      supabase.from("exam_results").select("*, exam_packages(title)").order("finished_at", { ascending: true }).then(unwrap),
      rpc<LeaderboardRow[]>("get_leaderboard", {}),
      supabase.from("passing_grade_settings").select("*").eq("need_type", "umum").maybeSingle().then(unwrap),
      // aman bila migrasi target SKB belum dipasang di database
      Promise.resolve(supabase.from("students").select("target_instansi, target_formasi, target_updated_at, skb_jabatan(nama)").maybeSingle())
        .then((r) => (r.error ? null : r.data)).catch(() => null),
    ]);
    return { results: results as ResultRow[], ranking, passing: passing as PassingGrade | null, target: target as unknown as TargetRow | null };
  }, []);

  if (loading) return <Loading />;
  if (error) return <ErrorState message={error} onRetry={reload} />;
  const { results, ranking, passing, target } = data!;
  const skd = results.filter((r) => r.exam_kind === "SKD" && r.mode === "simulasi");
  const last = skd[skd.length - 1];
  const best = skd.reduce<ResultRow | null>((b, r) => (!b || r.total_score > b.total_score ? r : b), null);
  const avg = skd.length ? skd.reduce((s, r) => s + r.total_score, 0) / skd.length : null;
  const comp = aggregateCompetency(results.filter((r) => r.exam_kind === "SKD"));
  const { strongest, weakest } = strongestWeakest(comp);
  const recs = recommendations(comp);
  const me = ranking.find((r) => r.is_me);

  return (
    <div>
      <PageHeader
        title={`Halo, ${account?.full_name?.split(" ")[0] ?? "Peserta"} 👋`}
        subtitle={<>
          {account?.student?.participant_number && <>No. peserta {account.student.participant_number} · </>}
          {account?.student?.study_group && <>Kelompok {account.student.study_group} · </>}
          {account?.student?.teacher_name ? <>Mentor: {account.student.teacher_name}</> : "Pantau perkembangan nilai SKD Anda."}
        </>}
        actions={<Link to="/peserta/paket"><Button icon={<ClipboardCheck className="h-4 w-4" />}>Mulai Simulasi</Button></Link>}
      />

      <div className="grid grid-cols-2 gap-4 lg:grid-cols-5">
        <StatCard label="Total simulasi" value={skd.length} hint={`${results.length} termasuk latihan & SKB`} icon={<BarChart3 className="h-5 w-5" />} />
        <StatCard label="Nilai tertinggi" value={best ? best.total_score : "–"} hint={best ? fmtDate(best.finished_at) : "Belum ada"} icon={<Award className="h-5 w-5" />} tone="gold" />
        <StatCard label="Rata-rata" value={avg !== null ? fmtNum(avg, 1) : "–"} hint="Simulasi SKD" icon={<TrendingUp className="h-5 w-5" />} tone="blue" />
        <StatCard label="Nilai terakhir" value={last ? last.total_score : "–"} hint={last ? fmtDate(last.finished_at) : "Belum ada"} icon={<Target className="h-5 w-5" />} tone="green" />
        <StatCard label="Ranking" value={me ? `#${me.rank}` : "–"} hint={me ? `dari ${ranking.length} peserta` : "Selesaikan simulasi SKD"} icon={<Medal className="h-5 w-5" />} tone="navy" />
      </div>

      <Card className="mt-6 flex flex-wrap items-center justify-between gap-4 border-gold/40 bg-gradient-to-r from-gold-50 to-white">
        <div className="flex items-start gap-3">
          <span className="grid h-11 w-11 shrink-0 place-items-center rounded-xl bg-navy text-gold"><Crosshair className="h-5 w-5" /></span>
          {target?.target_updated_at ? (
            <div>
              <p className="text-xs font-semibold uppercase tracking-wide text-slate-500">Target formasi</p>
              <p className="font-bold text-navy">{target.skb_jabatan?.nama ?? "Jabatan lain"}</p>
              <p className="text-sm text-slate-600">{target.target_instansi}{target.target_formasi ? ` · ${target.target_formasi}` : ""}</p>
            </div>
          ) : (
            <div>
              <p className="font-bold text-navy">Tentukan instansi & jabatan yang Anda incar</p>
              <p className="text-sm text-slate-600">Kami petakan jenis tes SKB dan materi yang paling relevan untuk Anda.</p>
            </div>
          )}
        </div>
        <Link to="/peserta/target"><Button variant={target?.target_updated_at ? "outline" : "gold"}>{target?.target_updated_at ? "Lihat peta SKB" : "Pilih target formasi"}</Button></Link>
      </Card>

      {skd.length === 0 ? (
        <div className="mt-6">
          <EmptyState title="Belum ada simulasi SKD" description="Kerjakan simulasi CAT SKD pertama Anda untuk melihat grafik perkembangan dan analisis kompetensi."
            action={<Link to="/peserta/paket"><Button>Lihat paket</Button></Link>} />
        </div>
      ) : (
        <div className="mt-6 grid gap-6 lg:grid-cols-3">
          <Card className="lg:col-span-2">
            <h2 className="font-bold text-navy">Grafik perkembangan SKD</h2>
            <p className="mb-3 text-xs text-slate-500">Garis putus-putus: nilai kumulatif 311 (acuan kebutuhan khusus cum laude/diaspora).</p>
            <ScoreTrendChart data={skd.map((r, i) => ({ label: `#${i + 1}`, total: r.total_score, twk: r.score_twk, tiu: r.score_tiu, tkp: r.score_tkp }))} />
          </Card>
          <Card>
            <div className="flex items-center justify-between">
              <h2 className="font-bold text-navy">Simulasi terakhir</h2>
              <PassBadge passed={last.passed} />
            </div>
            <p className="mb-2 text-xs text-slate-500">{last.exam_packages?.title} · ambang batas {last.pass_detail?.label ?? "umum"}</p>
            <SubtestCompareChart height={210} items={[
              { subtest: "TWK", value: last.score_twk ?? 0, max: 150, passing: passing?.twk_min },
              { subtest: "TIU", value: last.score_tiu ?? 0, max: 175, passing: passing?.tiu_min },
              { subtest: "TKP", value: last.score_tkp ?? 0, max: 225, passing: passing?.tkp_min },
            ]} />
            <p className="mt-2 text-[11px] text-slate-500">Batang merah muda = ambang batas kebutuhan umum (TWK 65, TIU 80, TKP 166).</p>
          </Card>
        </div>
      )}

      {comp.length > 0 && (
        <div className="mt-6 grid gap-6 lg:grid-cols-3">
          <Card className="lg:col-span-2">
            <h2 className="mb-3 font-bold text-navy">Analisis kompetensi (seluruh latihan SKD)</h2>
            <CompetencyChart items={comp} />
          </Card>
          <div className="space-y-6">
            <Card>
              <h3 className="font-bold text-navy">Kompetensi terkuat</h3>
              <ul className="mt-3 space-y-2">
                {strongest.map((c) => (
                  <li key={c.subtest + c.materi} className="flex items-center justify-between text-sm">
                    <span>{c.materi} <span className="text-xs text-slate-400">({c.subtest})</span></span>
                    <Badge tone="green">{c.percent}%</Badge>
                  </li>
                ))}
              </ul>
            </Card>
            <Card>
              <h3 className="font-bold text-navy">Perlu ditingkatkan</h3>
              <ul className="mt-3 space-y-2">
                {weakest.map((c) => (
                  <li key={c.subtest + c.materi} className="flex items-center justify-between text-sm">
                    <span>{c.materi} <span className="text-xs text-slate-400">({c.subtest})</span></span>
                    <Badge tone={c.percent < 60 ? "red" : "amber"}>{c.percent}%</Badge>
                  </li>
                ))}
              </ul>
              {recs.length > 0 && <p className="mt-3 rounded-xl bg-gold-50 p-3 text-xs text-gold-700"><strong>Saran:</strong> {recs[0].tip}</p>}
            </Card>
          </div>
        </div>
      )}

      <Card className="mt-6">
        <div className="mb-3 flex items-center justify-between">
          <h2 className="font-bold text-navy">Riwayat terbaru</h2>
          <Link to="/peserta/riwayat" className="text-sm font-semibold text-royal">Lihat semua</Link>
        </div>
        {results.length === 0 ? <p className="text-sm text-slate-500">Belum ada riwayat ujian.</p> : (
          <ul className="divide-y divide-slate-100">
            {[...results].reverse().slice(0, 5).map((r) => (
              <li key={r.id} className="flex flex-wrap items-center justify-between gap-2 py-3">
                <div>
                  <div className="font-semibold">{r.exam_packages?.title ?? "Paket"}</div>
                  <div className="text-xs text-slate-500">{fmtDateTime(r.finished_at)} · {r.exam_kind} {r.mode}</div>
                </div>
                <div className="flex items-center gap-3">
                  <span className="font-bold">{r.total_score}<span className="text-xs font-normal text-slate-400">/{r.max_score}</span></span>
                  <PassBadge passed={r.passed} compact />
                  <Link to={`/peserta/hasil/${r.id}`} className="text-sm font-semibold text-royal">Detail</Link>
                </div>
              </li>
            ))}
          </ul>
        )}
      </Card>
    </div>
  );
}
