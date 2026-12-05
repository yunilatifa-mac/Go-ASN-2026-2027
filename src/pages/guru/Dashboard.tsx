import { Activity, Award, CheckCircle2, Users } from "lucide-react";
import { Link } from "react-router-dom";
import { CompetencyChart } from "@/components/charts";
import { Badge, Card, EmptyState, ErrorState, Loading, PageHeader, StatCard } from "@/components/ui";
import { useAuth } from "@/context/AuthContext";
import { aggregateCompetency, strongestWeakest } from "@/lib/analysis";
import { fmtDateTime, fmtNum } from "@/lib/format";
import { useAsync } from "@/lib/useAsync";
import { PassBadge } from "@/pages/shared/ResultPage";
import { loadGuruData } from "./useGuruData";

export default function GuruDashboard() {
  const { account } = useAuth();
  const { data, loading, error, reload } = useAsync(() => loadGuruData(account!.teacher_id!), [account?.teacher_id]);

  if (loading) return <Loading />;
  if (error) return <ErrorState message={error} onRetry={reload} />;
  const { students, results } = data!;
  const withSkd = students.filter((s) => s.best !== null);
  const avgBest = withSkd.length ? withSkd.reduce((a, s) => a + (s.best ?? 0), 0) / withSkd.length : null;
  const passed = students.filter((s) => s.last?.passed === true).length;
  const weekAgo = Date.now() - 7 * 86400_000;
  const activeWeek = new Set(results.filter((r) => new Date(r.finished_at).getTime() > weekAgo).map((r) => r.student_id)).size;
  const comp = aggregateCompetency(results.filter((r) => r.exam_kind === "SKD"));
  const { weakest } = strongestWeakest(comp);
  const top = [...withSkd].sort((a, b) => (b.best ?? 0) - (a.best ?? 0)).slice(0, 5);

  return (
    <div>
      <PageHeader title="Dashboard Guru / Mentor" subtitle="Pantau perkembangan peserta bimbingan Anda." />
      <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
        <StatCard label="Peserta bimbingan" value={students.length} icon={<Users className="h-5 w-5" />} />
        <StatCard label="Rata-rata nilai terbaik" value={avgBest !== null ? fmtNum(avgBest, 1) : "–"} icon={<Award className="h-5 w-5" />} tone="gold" />
        <StatCard label="Memenuhi ambang batas" value={passed} hint="Berdasarkan simulasi terakhir" icon={<CheckCircle2 className="h-5 w-5" />} tone="green" />
        <StatCard label="Aktif 7 hari terakhir" value={activeWeek} icon={<Activity className="h-5 w-5" />} tone="blue" />
      </div>

      {students.length === 0 ? (
        <div className="mt-6"><EmptyState title="Belum ada peserta bimbingan" description="Super admin dapat menetapkan peserta kepada Anda melalui menu Pengguna." /></div>
      ) : (
        <div className="mt-6 grid gap-6 lg:grid-cols-3">
          <Card className="lg:col-span-2">
            <h2 className="mb-3 font-bold text-navy">Analisis TWK, TIU, TKP seluruh peserta</h2>
            {comp.length ? <CompetencyChart items={comp} /> : <p className="text-sm text-slate-500">Belum ada hasil SKD.</p>}
          </Card>
          <div className="space-y-6">
            <Card>
              <h3 className="font-bold text-navy">Materi yang perlu diperkuat</h3>
              <ul className="mt-3 space-y-2">
                {weakest.map((c) => <li key={c.subtest + c.materi} className="flex justify-between text-sm"><span>{c.materi} <span className="text-xs text-slate-400">({c.subtest})</span></span><Badge tone={c.percent < 60 ? "red" : "amber"}>{c.percent}%</Badge></li>)}
                {!weakest.length && <li className="text-sm text-slate-500">Belum ada data.</li>}
              </ul>
            </Card>
            <Card>
              <div className="flex items-center justify-between"><h3 className="font-bold text-navy">Peringkat teratas</h3><Link to="/guru/ranking" className="text-sm font-semibold text-royal">Ranking</Link></div>
              <ol className="mt-3 space-y-2">
                {top.map((s, i) => (
                  <li key={s.id} className="flex items-center justify-between text-sm">
                    <Link to={`/guru/peserta/${s.id}`} className="font-semibold hover:text-royal">{i + 1}. {s.name}</Link>
                    <span className="font-bold">{s.best}</span>
                  </li>
                ))}
                {!top.length && <li className="text-sm text-slate-500">Belum ada simulasi SKD.</li>}
              </ol>
            </Card>
          </div>
        </div>
      )}

      {results.length > 0 && (
        <Card className="mt-6">
          <h2 className="mb-3 font-bold text-navy">Hasil simulasi terbaru</h2>
          <ul className="divide-y divide-slate-100">
            {[...results].reverse().slice(0, 8).map((r) => {
              const st = students.find((s) => s.id === r.student_id);
              return (
                <li key={r.id} className="flex flex-wrap items-center justify-between gap-2 py-3">
                  <div>
                    <div className="font-semibold">{st?.name}</div>
                    <div className="text-xs text-slate-500">{r.exam_packages?.title} · {fmtDateTime(r.finished_at)}</div>
                  </div>
                  <div className="flex items-center gap-3">
                    <span className="font-bold">{r.total_score}/{r.max_score}</span>
                    <PassBadge passed={r.passed} compact />
                    <Link to={`/guru/hasil/${r.id}`} className="text-sm font-semibold text-royal">Detail</Link>
                  </div>
                </li>
              );
            })}
          </ul>
        </Card>
      )}
    </div>
  );
}
