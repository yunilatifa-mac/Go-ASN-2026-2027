import { Download, Search } from "lucide-react";
import { useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { Button, EmptyState, ErrorState, Input, Loading, PageHeader, Table, Td, Th } from "@/components/ui";
import { useAuth } from "@/context/AuthContext";
import { downloadCsv, today } from "@/lib/csv";
import { fmtDate } from "@/lib/format";
import { useAsync } from "@/lib/useAsync";
import { PassBadge } from "@/pages/shared/ResultPage";
import { loadGuruData } from "./useGuruData";

export default function GuruStudents() {
  const { account } = useAuth();
  const [q, setQ] = useState("");
  const { data, loading, error, reload } = useAsync(() => loadGuruData(account!.teacher_id!), [account?.teacher_id]);
  const rows = useMemo(() => (data?.students ?? []).filter((s) =>
    !q || s.name.toLowerCase().includes(q.toLowerCase()) || (s.participant_number ?? "").includes(q) || (s.study_group ?? "").toLowerCase().includes(q.toLowerCase())), [data, q]);

  const exportCsv = () => {
    const out: Record<string, unknown>[] = [];
    for (const s of data?.students ?? []) {
      if (!s.results.length) out.push({ Nama: s.name, "No. peserta": s.participant_number ?? "", Kelompok: s.study_group ?? "", Tanggal: "", Paket: "Belum ada hasil" });
      for (const r of s.results) out.push({
        Nama: s.name, "No. peserta": s.participant_number ?? "", Kelompok: s.study_group ?? "", Tanggal: fmtDate(r.finished_at),
        Paket: r.exam_packages?.title ?? "", Jenis: `${r.exam_kind} ${r.mode}`, TWK: r.score_twk ?? "", TIU: r.score_tiu ?? "", TKP: r.score_tkp ?? "",
        Total: r.total_score, Maksimal: r.max_score, Status: r.passed === null ? "Tidak dinilai" : r.passed ? "Memenuhi" : "Belum memenuhi",
      });
    }
    downloadCsv(`rekap-peserta-bimbingan-${today()}`, out);
  };

  return (
    <div>
      <PageHeader title="Peserta Bimbingan" subtitle="Hanya peserta yang menjadi tanggung jawab Anda yang ditampilkan."
        actions={<Button variant="outline" icon={<Download className="h-4 w-4" />} onClick={exportCsv} disabled={!data?.students.length}>Unduh rekap hasil</Button>} />
      <div className="relative mb-4 max-w-sm">
        <Search className="pointer-events-none absolute left-3 top-3 h-4 w-4 text-slate-400" />
        <Input className="pl-9" placeholder="Cari nama, nomor, kelompok…" value={q} onChange={(e) => setQ(e.target.value)} />
      </div>
      {loading ? <Loading /> : error ? <ErrorState message={error} onRetry={reload} /> : rows.length === 0 ? (
        <EmptyState title="Tidak ada peserta" description={q ? "Tidak ada yang cocok dengan pencarian." : "Belum ada peserta yang ditetapkan kepada Anda."} />
      ) : (
        <Table>
          <thead><tr><Th>Nama</Th><Th>No. peserta</Th><Th>Kelompok</Th><Th>Simulasi SKD</Th><Th>Terbaik</Th><Th>Terakhir</Th><Th>Status terakhir</Th><Th /></tr></thead>
          <tbody>
            {rows.map((s) => (
              <tr key={s.id} className="hover:bg-slate-50">
                <Td className="font-semibold">{s.name}</Td>
                <Td>{s.participant_number ?? "–"}</Td>
                <Td>{s.study_group ?? "–"}</Td>
                <Td>{s.skdCount}</Td>
                <Td className="font-bold">{s.best ?? "–"}</Td>
                <Td>{s.last ? `${s.last.total_score} (${fmtDate(s.last.finished_at)})` : "–"}</Td>
                <Td>{s.last ? <PassBadge passed={s.last.passed} compact /> : "–"}</Td>
                <Td><Link to={`/guru/peserta/${s.id}`} className="font-semibold text-royal">Analisis</Link></Td>
              </tr>
            ))}
          </tbody>
        </Table>
      )}
    </div>
  );
}
