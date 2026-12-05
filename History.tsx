import { useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { Badge, EmptyState, ErrorState, Loading, PageHeader, Table, Tabs, Td, Th } from "@/components/ui";
import { fmtDateTime, pct } from "@/lib/format";
import { supabase } from "@/lib/supabase";
import type { ExamResult } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";
import { PassBadge } from "@/pages/shared/ResultPage";

type Row = ExamResult & { exam_packages: { title: string } | null };
type F = "semua" | "SKD" | "SKB";

export default function PesertaHistory() {
  const [f, setF] = useState<F>("semua");
  const { data, loading, error, reload } = useAsync(async () =>
    unwrap(await supabase.from("exam_results").select("*, exam_packages(title)").order("finished_at", { ascending: false })) as Row[], []);
  const rows = useMemo(() => (data ?? []).filter((r) => f === "semua" || r.exam_kind === f), [data, f]);

  return (
    <div>
      <PageHeader title="Riwayat Ujian" subtitle="Seluruh hasil simulasi dan latihan Anda tersimpan permanen." />
      <Tabs<F> value={f} onChange={setF} items={[{ value: "semua", label: "Semua" }, { value: "SKD", label: "SKD" }, { value: "SKB", label: "SKB" }]} />
      <div className="mt-4">
        {loading ? <Loading /> : error ? <ErrorState message={error} onRetry={reload} /> : rows.length === 0 ? (
          <EmptyState title="Belum ada riwayat" description="Hasil ujian akan muncul di sini setelah Anda menyelesaikan simulasi." />
        ) : (
          <Table>
            <thead><tr><Th>Tanggal</Th><Th>Paket</Th><Th>Jenis</Th><Th>TWK</Th><Th>TIU</Th><Th>TKP</Th><Th>Total</Th><Th>Status</Th><Th /></tr></thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.id} className="hover:bg-slate-50">
                  <Td className="whitespace-nowrap text-xs">{fmtDateTime(r.finished_at)}</Td>
                  <Td className="font-semibold">{r.exam_packages?.title ?? "–"}</Td>
                  <Td><Badge tone={r.exam_kind === "SKD" ? "blue" : "green"}>{r.exam_kind} {r.mode}</Badge></Td>
                  <Td>{r.score_twk ?? "–"}</Td><Td>{r.score_tiu ?? "–"}</Td><Td>{r.score_tkp ?? "–"}</Td>
                  <Td className="font-bold">{r.total_score}<span className="text-xs font-normal text-slate-400">/{r.max_score} ({pct(r.total_score, r.max_score)}%)</span></Td>
                  <Td><PassBadge passed={r.passed} compact /></Td>
                  <Td><Link to={`/peserta/hasil/${r.id}`} className="font-semibold text-royal">Detail</Link></Td>
                </tr>
              ))}
            </tbody>
          </Table>
        )}
      </div>
    </div>
  );
}
