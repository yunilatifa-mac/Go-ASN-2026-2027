import { ArrowLeft, Download } from "lucide-react";
import { Link, useParams } from "react-router-dom";
import { CompetencyChart, ScoreTrendChart } from "@/components/charts";
import { Badge, Button, Card, EmptyState, ErrorState, Loading, PageHeader, StatCard, Table, Td, Th } from "@/components/ui";
import { useAuth } from "@/context/AuthContext";
import { aggregateCompetency, recommendations, strongestWeakest } from "@/lib/analysis";
import { downloadCsv, today } from "@/lib/csv";
import { fmtDate, fmtDateTime, fmtNum } from "@/lib/format";
import { supabase } from "@/lib/supabase";
import type { ExamResult } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";
import { PassBadge } from "@/pages/shared/ResultPage";

type Row = ExamResult & { exam_packages: { title: string } | null };

export default function StudentDetail() {
  const { studentId = "" } = useParams();
  const { account } = useAuth();
  const base = account?.role === "guru" ? "/guru" : "/admin";
  const { data, loading, error, reload } = useAsync(async () => {
    const [student, results, target] = await Promise.all([
      supabase.from("students").select("id, participant_number, study_group, is_netra, is_kdkmp_knmp, tpk_score, profiles(full_name)").eq("id", studentId).maybeSingle().then(unwrap),
      supabase.from("exam_results").select("*, exam_packages(title)").eq("student_id", studentId).order("finished_at", { ascending: true }).then(unwrap),
      Promise.resolve(supabase.from("students").select("target_instansi, target_formasi, target_updated_at, skb_jabatan(nama)").eq("id", studentId).maybeSingle())
        .then((r) => (r.error ? null : r.data)).catch(() => null),
    ]);
    return { target: target as unknown as { target_instansi: string | null; target_formasi: string | null; target_updated_at: string | null; skb_jabatan: { nama: string } | null } | null, student: student as unknown as { id: string; participant_number: string | null; study_group: string | null; profiles: { full_name: string } | null } | null, results: results as Row[] };
  }, [studentId]);

  if (loading) return <Loading />;
  if (error) return <ErrorState message={error} onRetry={reload} />;
  if (!data?.student) return <EmptyState title="Peserta tidak ditemukan" description="Peserta ini bukan bimbingan Anda atau sudah dihapus." />;
  const { student, results, target } = data;
  const skd = results.filter((r) => r.exam_kind === "SKD" && r.mode === "simulasi");
  const comp = aggregateCompetency(results.filter((r) => r.exam_kind === "SKD"));
  const { weakest, strongest } = strongestWeakest(comp);
  const recs = recommendations(comp, 4);
  const best = skd.length ? Math.max(...skd.map((r) => r.total_score)) : null;
  const avg = skd.length ? skd.reduce((s, r) => s + r.total_score, 0) / skd.length : null;
  const name = student.profiles?.full_name ?? "Peserta";

  const exportCsv = () => downloadCsv(`rekap-${name.replace(/\s+/g, "-")}-${today()}`, [...results].reverse().map((r) => ({
    Tanggal: fmtDateTime(r.finished_at), Paket: r.exam_packages?.title ?? "", Jenis: `${r.exam_kind} ${r.mode}`,
    TWK: r.score_twk ?? "", TIU: r.score_tiu ?? "", TKP: r.score_tkp ?? "", SKB: r.score_skb_raw ?? "", "Bonus TPK": r.score_skb_bonus ?? "",
    Total: r.total_score, Maksimal: r.max_score, Dijawab: r.answered_count, Kosong: r.blank_count,
    Status: r.passed === null ? "Tidak dinilai" : r.passed ? "Memenuhi" : "Belum memenuhi",
  })));

  return (
    <div>
      <Link to={account?.role === "guru" ? "/guru/peserta" : "/admin/pengguna"} className="mb-4 inline-flex items-center gap-1 text-sm font-semibold text-royal"><ArrowLeft className="h-4 w-4" /> Kembali</Link>
      <PageHeader title={name}
        subtitle={[student.participant_number && `No. ${student.participant_number}`, student.study_group && `Kelompok ${student.study_group}`].filter(Boolean).join(" · ") || "Detail perkembangan peserta"}
        actions={<Button variant="outline" icon={<Download className="h-4 w-4" />} onClick={exportCsv} disabled={!results.length}>Unduh rekap</Button>} />

      {target?.target_updated_at && (() => {
        const t = target;
        return (
          <Card className="mb-4 flex items-center gap-3 border-gold/40 bg-gold-50/40">
            <Badge tone="gold">Target formasi</Badge>
            <span className="text-sm text-navy"><strong>{t.skb_jabatan?.nama ?? "Jabatan lain"}</strong> · {t.target_instansi}{t.target_formasi ? ` · ${t.target_formasi}` : ""}</span>
          </Card>
        );
      })()}
      <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
        <StatCard label="Simulasi SKD" value={skd.length} />
        <StatCard label="Nilai tertinggi" value={best ?? "–"} tone="gold" />
        <StatCard label="Rata-rata" value={avg !== null ? fmtNum(avg, 1) : "–"} tone="blue" />
        <StatCard label="Status terakhir" value={skd.length ? <PassBadge passed={skd[skd.length - 1].passed} compact /> : "–"} tone="green" />
      </div>

      {results.length === 0 ? <div className="mt-6"><EmptyState title="Belum ada hasil ujian" /></div> : (
        <>
          <div className="mt-6 grid gap-6 lg:grid-cols-3">
            <Card className="lg:col-span-2">
              <h2 className="mb-3 font-bold text-navy">Perkembangan nilai SKD</h2>
              {skd.length ? <ScoreTrendChart data={skd.map((r, i) => ({ label: `#${i + 1}`, total: r.total_score, twk: r.score_twk, tiu: r.score_tiu, tkp: r.score_tkp }))} />
                : <p className="text-sm text-slate-500">Belum ada simulasi SKD lengkap.</p>}
            </Card>
            <Card>
              <h2 className="font-bold text-navy">Materi yang menjadi kelemahan</h2>
              <ul className="mt-3 space-y-2">
                {weakest.map((c) => <li key={c.subtest + c.materi} className="flex justify-between text-sm"><span>{c.materi} <span className="text-xs text-slate-400">({c.subtest})</span></span><Badge tone={c.percent < 60 ? "red" : "amber"}>{c.percent}%</Badge></li>)}
              </ul>
              <h3 className="mt-5 font-bold text-navy">Kompetensi terkuat</h3>
              <ul className="mt-2 space-y-2">
                {strongest.map((c) => <li key={c.subtest + c.materi} className="flex justify-between text-sm"><span>{c.materi}</span><Badge tone="green">{c.percent}%</Badge></li>)}
              </ul>
              {recs[0] && <p className="mt-4 rounded-xl bg-gold-50 p-3 text-xs text-gold-700"><strong>Saran bimbingan:</strong> {recs[0].tip}</p>}
            </Card>
          </div>
          <Card className="mt-6">
            <h2 className="mb-3 font-bold text-navy">Analisis TWK, TIU, TKP per kompetensi</h2>
            <CompetencyChart items={comp} />
          </Card>
          <h2 className="mb-3 mt-8 text-lg font-bold text-navy">Riwayat simulasi</h2>
          <Table>
            <thead><tr><Th>Tanggal</Th><Th>Paket</Th><Th>TWK</Th><Th>TIU</Th><Th>TKP</Th><Th>Total</Th><Th>Status</Th><Th /></tr></thead>
            <tbody>
              {[...results].reverse().map((r) => (
                <tr key={r.id}>
                  <Td className="text-xs">{fmtDate(r.finished_at)}</Td>
                  <Td className="font-semibold">{r.exam_packages?.title ?? "–"} <span className="text-xs font-normal text-slate-400">{r.exam_kind} {r.mode}</span></Td>
                  <Td>{r.score_twk ?? "–"}</Td><Td>{r.score_tiu ?? "–"}</Td><Td>{r.score_tkp ?? "–"}</Td>
                  <Td className="font-bold">{r.total_score}/{r.max_score}</Td>
                  <Td><PassBadge passed={r.passed} compact /></Td>
                  <Td><Link className="font-semibold text-royal" to={`${base}/hasil/${r.id}`}>Detail</Link></Td>
                </tr>
              ))}
            </tbody>
          </Table>
        </>
      )}
    </div>
  );
}
