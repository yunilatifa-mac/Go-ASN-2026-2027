import { Download, Search } from "lucide-react";
import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { useToast } from "@/components/Toast";
import { Button, Card, EmptyState, ErrorState, Field, Input, Loading, PageHeader, Select, Table, Td, Th } from "@/components/ui";
import { downloadCsv, today } from "@/lib/csv";
import { fmtDateTime, NEED_LABELS, pct } from "@/lib/format";
import { errorMessage, supabase } from "@/lib/supabase";
import type { ExamResult } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";
import { PassBadge } from "@/pages/shared/ResultPage";

type Row = ExamResult & {
  exam_packages: { title: string } | null;
  students: { participant_number: string | null; study_group: string | null; profiles: { full_name: string } | null } | null;
};
const PAGE = 50;

export default function AdminResults() {
  const toast = useToast();
  const [f, setF] = useState({ pkg: "", kind: "", status: "", from: "", to: "", q: "" });
  const [page, setPage] = useState(0);
  const [exporting, setExporting] = useState(false);
  useEffect(() => setPage(0), [f]);

  const pkgs = useAsync(async () => (unwrap(await supabase.from("exam_packages").select("id, title").order("title")) as { id: string; title: string }[]).sort((a, b) => a.title.localeCompare(b.title, "id", { numeric: true })), []);

  function build(range?: [number, number]) {
    let q = supabase.from("exam_results")
      .select("*, exam_packages(title), students!inner(participant_number, study_group, profiles!inner(full_name))", { count: "exact" })
      .order("finished_at", { ascending: false });
    if (f.pkg) q = q.eq("package_id", f.pkg);
    if (f.kind) q = q.eq("exam_kind", f.kind);
    if (f.status === "lulus") q = q.eq("passed", true);
    if (f.status === "belum") q = q.eq("passed", false);
    if (f.status === "na") q = q.is("passed", null);
    if (f.from) q = q.gte("finished_at", new Date(f.from + "T00:00:00").toISOString());
    if (f.to) q = q.lte("finished_at", new Date(f.to + "T23:59:59").toISOString());
    if (f.q) q = q.ilike("students.profiles.full_name", `%${f.q.replace(/[%,()]/g, "")}%`);
    return range ? q.range(range[0], range[1]) : q.range(0, 9999);
  }

  const list = useAsync(async () => {
    const { data, error, count } = await build([page * PAGE, page * PAGE + PAGE - 1]);
    if (error) throw error;
    return { rows: data as unknown as Row[], count: count ?? 0 };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [f, page]);

  async function exportCsv() {
    setExporting(true);
    try {
      const rows = unwrap(await build()) as unknown as Row[];
      downloadCsv(`laporan-hasil-ujian-${today()}`, rows.map((r) => ({
        Tanggal: fmtDateTime(r.finished_at), Nama: r.students?.profiles?.full_name ?? "", "No. peserta": r.students?.participant_number ?? "",
        Kelompok: r.students?.study_group ?? "", Paket: r.exam_packages?.title ?? "", Jenis: `${r.exam_kind} ${r.mode}`, Kebutuhan: NEED_LABELS[r.need_type],
        TWK: r.score_twk ?? "", TIU: r.score_tiu ?? "", TKP: r.score_tkp ?? "", "SKB murni": r.score_skb_raw ?? "", "Bonus TPK": r.score_skb_bonus ?? "",
        Total: r.total_score, Maksimal: r.max_score, "Capaian (%)": pct(r.total_score, r.max_score), Dijawab: r.answered_count, Kosong: r.blank_count,
        Status: r.passed === null ? "Tidak dinilai ambang batas" : r.passed ? "Memenuhi ambang batas" : "Belum memenuhi ambang batas",
      })));
    } catch (e) { toast(errorMessage(e), "error"); } finally { setExporting(false); }
  }

  return (
    <div>
      <PageHeader title="Hasil & Laporan" subtitle="Seluruh hasil ujian peserta tersimpan permanen."
        actions={<Button variant="outline" icon={<Download className="h-4 w-4" />} onClick={exportCsv} loading={exporting} disabled={!list.data?.count}>Unduh laporan CSV</Button>} />
      <Card className="mb-5 grid gap-3 sm:grid-cols-2 lg:grid-cols-6">
        <Field label="Cari nama"><div className="relative"><Search className="pointer-events-none absolute left-3 top-3 h-4 w-4 text-slate-400" />
          <Input className="pl-9" value={f.q} onChange={(e) => setF({ ...f, q: e.target.value })} /></div></Field>
        <Field label="Paket"><Select value={f.pkg} onChange={(e) => setF({ ...f, pkg: e.target.value })}>
          <option value="">Semua</option>{pkgs.data?.map((p) => <option key={p.id} value={p.id}>{p.title}</option>)}</Select></Field>
        <Field label="Jenis"><Select value={f.kind} onChange={(e) => setF({ ...f, kind: e.target.value })}><option value="">Semua</option><option>SKD</option><option>SKB</option></Select></Field>
        <Field label="Status"><Select value={f.status} onChange={(e) => setF({ ...f, status: e.target.value })}>
          <option value="">Semua</option><option value="lulus">Memenuhi</option><option value="belum">Belum memenuhi</option><option value="na">Tidak dinilai</option></Select></Field>
        <Field label="Dari"><Input type="date" value={f.from} onChange={(e) => setF({ ...f, from: e.target.value })} /></Field>
        <Field label="Sampai"><Input type="date" value={f.to} onChange={(e) => setF({ ...f, to: e.target.value })} /></Field>
      </Card>

      {list.loading ? <Loading /> : list.error ? <ErrorState message={list.error} onRetry={list.reload} /> : !list.data?.rows.length ? (
        <EmptyState title="Tidak ada hasil" description="Belum ada hasil ujian yang cocok dengan filter." />
      ) : (
        <>
          <Table>
            <thead><tr><Th>Tanggal</Th><Th>Peserta</Th><Th>Paket</Th><Th>TWK</Th><Th>TIU</Th><Th>TKP</Th><Th>Total</Th><Th>Status</Th><Th /></tr></thead>
            <tbody>
              {list.data.rows.map((r) => (
                <tr key={r.id} className="hover:bg-slate-50">
                  <Td className="whitespace-nowrap text-xs">{fmtDateTime(r.finished_at)}</Td>
                  <Td><Link to={`/admin/pengguna/peserta/${r.student_id}`} className="font-semibold hover:text-royal">{r.students?.profiles?.full_name}</Link>
                    <div className="text-xs text-slate-500">{r.students?.study_group}</div></Td>
                  <Td className="text-sm">{r.exam_packages?.title}<div className="text-xs text-slate-500">{r.exam_kind} {r.mode} · {NEED_LABELS[r.need_type]}</div></Td>
                  <Td>{r.score_twk ?? "–"}</Td><Td>{r.score_tiu ?? "–"}</Td><Td>{r.score_tkp ?? "–"}</Td>
                  <Td className="font-bold">{r.total_score}<span className="text-xs font-normal text-slate-400">/{r.max_score}</span></Td>
                  <Td><PassBadge passed={r.passed} compact /></Td>
                  <Td><Link to={`/admin/hasil/${r.id}`} className="font-semibold text-royal">Detail</Link></Td>
                </tr>
              ))}
            </tbody>
          </Table>
          <div className="mt-3 flex items-center justify-between text-sm text-slate-500">
            <span>{page * PAGE + 1}–{Math.min((page + 1) * PAGE, list.data.count)} dari {list.data.count}</span>
            <div className="flex gap-2">
              <Button size="sm" variant="outline" disabled={page === 0} onClick={() => setPage(page - 1)}>Sebelumnya</Button>
              <Button size="sm" variant="outline" disabled={(page + 1) * PAGE >= list.data.count} onClick={() => setPage(page + 1)}>Berikutnya</Button>
            </div>
          </div>
        </>
      )}
    </div>
  );
}
