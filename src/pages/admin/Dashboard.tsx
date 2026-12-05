import { BookOpenCheck, CheckCircle2, ClipboardList, GraduationCap, KeyRound, Package, PlayCircle, TrendingUp, Users, XCircle } from "lucide-react";
import { Link } from "react-router-dom";
import { Bar, BarChart, CartesianGrid, Cell, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { Button, Card, ErrorState, Loading, PageHeader, StatCard } from "@/components/ui";
import { fmtDateTime, fmtNum } from "@/lib/format";
import { rpc } from "@/lib/supabase";
import { useAsync } from "@/lib/useAsync";
import { PassBadge } from "@/pages/shared/ResultPage";

interface Stats {
  students: number; teachers: number; packages_skd: number; packages_skb: number; question_banks: number; questions: number;
  sessions_done: number; sessions_running: number; avg_skd: number | null; avg_skb: number | null;
  students_passed: number; students_not_passed: number; active_codes: number;
  recent: { id: string; full_name: string; package: string; total_score: number; max_score: number; passed: boolean | null; finished_at: string }[];
}

export default function AdminDashboard() {
  const { data: s, loading, error, reload } = useAsync(() => rpc<Stats>("admin_dashboard_stats"), []);
  if (loading) return <Loading />;
  if (error) return <ErrorState message={error} onRetry={reload} />;
  const st = s!;
  const passData = [
    { name: "Memenuhi", value: st.students_passed, color: "#10b981" },
    { name: "Belum memenuhi", value: st.students_not_passed, color: "#ef4444" },
    { name: "Belum simulasi", value: Math.max(0, st.students - st.students_passed - st.students_not_passed), color: "#cbd5e1" },
  ];

  return (
    <div>
      <PageHeader title="Dashboard Super Admin" subtitle="Ringkasan seluruh aktivitas platform GO ASN 2026."
        actions={<>
          <Link to="/admin/pengguna"><Button variant="outline" icon={<Users className="h-4 w-4" />}>Kelola pengguna</Button></Link>
          <Link to="/admin/paket"><Button icon={<Package className="h-4 w-4" />}>Kelola paket</Button></Link>
        </>} />
      <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
        <StatCard label="Total peserta" value={st.students} hint={`${st.active_codes} kode akses aktif`} icon={<Users className="h-5 w-5" />} />
        <StatCard label="Total guru" value={st.teachers} icon={<GraduationCap className="h-5 w-5" />} tone="blue" />
        <StatCard label="Paket SKD / SKB" value={`${st.packages_skd} / ${st.packages_skb}`} icon={<Package className="h-5 w-5" />} tone="gold" />
        <StatCard label="Bank soal" value={st.question_banks} hint={`${st.questions} butir soal`} icon={<BookOpenCheck className="h-5 w-5" />} tone="navy" />
        <StatCard label="Simulasi dikerjakan" value={st.sessions_done} hint={`${st.sessions_running} sedang berlangsung`} icon={<ClipboardList className="h-5 w-5" />} tone="blue" />
        <StatCard label="Rata-rata SKD" value={fmtNum(st.avg_skd, 1)} hint={`SKB: ${fmtNum(st.avg_skb, 1)}`} icon={<TrendingUp className="h-5 w-5" />} tone="gold" />
        <StatCard label="Memenuhi passing grade" value={st.students_passed} hint="Peserta (minimal sekali)" icon={<CheckCircle2 className="h-5 w-5" />} tone="green" />
        <StatCard label="Belum memenuhi" value={st.students_not_passed} hint="Peserta" icon={<XCircle className="h-5 w-5" />} tone="red" />
      </div>

      <div className="mt-6 grid gap-6 lg:grid-cols-3">
        <Card>
          <h2 className="mb-3 font-bold text-navy">Status ambang batas peserta</h2>
          <ResponsiveContainer width="100%" height={220}>
            <BarChart data={passData} margin={{ left: -20, right: 10 }}>
              <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" vertical={false} />
              <XAxis dataKey="name" tick={{ fontSize: 11, fill: "#64748b" }} />
              <YAxis allowDecimals={false} tick={{ fontSize: 11, fill: "#64748b" }} />
              <Tooltip />
              <Bar dataKey="value" name="Peserta" radius={[8, 8, 0, 0]}>{passData.map((d) => <Cell key={d.name} fill={d.color} />)}</Bar>
            </BarChart>
          </ResponsiveContainer>
        </Card>
        <Card className="lg:col-span-2">
          <div className="mb-3 flex items-center justify-between">
            <h2 className="font-bold text-navy">Hasil terbaru</h2>
            <Link to="/admin/hasil" className="text-sm font-semibold text-royal">Semua hasil</Link>
          </div>
          {st.recent.length === 0 ? <p className="text-sm text-slate-500">Belum ada ujian yang diselesaikan.</p> : (
            <ul className="divide-y divide-slate-100">
              {st.recent.map((r) => (
                <li key={r.id} className="flex flex-wrap items-center justify-between gap-2 py-2.5">
                  <div><div className="font-semibold">{r.full_name}</div><div className="text-xs text-slate-500">{r.package} · {fmtDateTime(r.finished_at)}</div></div>
                  <div className="flex items-center gap-3"><span className="font-bold">{r.total_score}/{r.max_score}</span><PassBadge passed={r.passed} compact />
                    <Link to={`/admin/hasil/${r.id}`} className="text-sm font-semibold text-royal">Detail</Link></div>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>

      <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        {[
          { to: "/admin/pengguna", icon: <KeyRound className="h-5 w-5" />, t: "Buat kode akses", d: "Tambah peserta & cetak kode" },
          { to: "/admin/bank-soal", icon: <BookOpenCheck className="h-5 w-5" />, t: "Bank soal", d: "Tambah, ubah, pembahasan" },
          { to: "/admin/impor", icon: <PlayCircle className="h-5 w-5" />, t: "Impor soal massal", d: "Dari file CSV" },
          { to: "/admin/pengaturan", icon: <ClipboardList className="h-5 w-5" />, t: "Pengaturan ujian", d: "Durasi, bobot, passing grade" },
        ].map((x) => (
          <Link key={x.to} to={x.to}><Card className="h-full transition hover:-translate-y-0.5 hover:shadow-lg">
            <div className="mb-2 inline-flex rounded-xl bg-royal-50 p-2 text-royal">{x.icon}</div>
            <div className="font-bold text-navy">{x.t}</div><div className="text-sm text-slate-500">{x.d}</div>
          </Card></Link>
        ))}
      </div>
    </div>
  );
}
