import clsx from "clsx";
import { Download, Medal } from "lucide-react";
import { useState } from "react";
import { Badge, Button, Card, EmptyState, ErrorState, Field, Input, Loading, PageHeader, Select, Table, Td, Th, Toggle } from "@/components/ui";
import { useAuth } from "@/context/AuthContext";
import { downloadCsv, today } from "@/lib/csv";
import { fmtDate } from "@/lib/format";
import { rpc } from "@/lib/supabase";
import type { LeaderboardRow } from "@/lib/types";
import { useAsync } from "@/lib/useAsync";

export default function RankingPage() {
  const { account } = useAuth();
  const role = account?.role;
  const [pkg, setPkg] = useState("");
  const [from, setFrom] = useState("");
  const [to, setTo] = useState("");
  const [group, setGroup] = useState("");
  const [onlyMine, setOnlyMine] = useState(role === "guru");

  const meta = useAsync(async () => {
    const [packages, groups] = await Promise.all([
      rpc<{ id: string; title: string }[]>("list_ranking_packages"),
      rpc<string[]>("list_study_groups"),
    ]);
    return { packages, groups };
  }, []);

  const { data, loading, error, reload } = useAsync(() => rpc<LeaderboardRow[]>("get_leaderboard", {
    p_package_id: pkg || null,
    p_from: from ? new Date(from + "T00:00:00").toISOString() : null,
    p_to: to ? new Date(to + "T23:59:59").toISOString() : null,
    p_group: group || null,
    p_only_mine: role === "guru" && onlyMine,
  }), [pkg, from, to, group, onlyMine, role]);

  const exportCsv = () => downloadCsv(`ranking-goasn-${today()}`, (data ?? []).map((r) => ({
    Ranking: r.rank, Nama: r.full_name, Kelompok: r.study_group ?? "", "Nilai terbaik SKD": r.best_total,
    TWK: r.score_twk, TIU: r.score_tiu, TKP: r.score_tkp, "Jumlah simulasi": r.attempts, "Tanggal nilai terbaik": fmtDate(r.best_at),
  })));

  return (
    <div>
      <PageHeader title="Ranking Peserta"
        subtitle="Urutan berdasarkan nilai SKD tertinggi; bila sama, dibandingkan TKP, lalu TIU, lalu TWK."
        actions={role !== "peserta" && <Button variant="outline" icon={<Download className="h-4 w-4" />} onClick={exportCsv} disabled={!data?.length}>Unduh CSV</Button>} />

      <Card className="mb-5 grid gap-4 sm:grid-cols-2 lg:grid-cols-5">
        <Field label="Paket">
          <Select value={pkg} onChange={(e) => setPkg(e.target.value)}>
            <option value="">Semua paket simulasi SKD</option>
            {meta.data?.packages.map((p) => <option key={p.id} value={p.id}>{p.title}</option>)}
          </Select>
        </Field>
        <Field label="Dari tanggal"><Input type="date" value={from} onChange={(e) => setFrom(e.target.value)} /></Field>
        <Field label="Sampai tanggal"><Input type="date" value={to} min={from || undefined} onChange={(e) => setTo(e.target.value)} /></Field>
        <Field label="Kelompok belajar">
          <Select value={group} onChange={(e) => setGroup(e.target.value)}>
            <option value="">Semua kelompok</option>
            {meta.data?.groups.map((g) => <option key={g} value={g}>{g}</option>)}
          </Select>
        </Field>
        {role === "guru" && (
          <div className="flex items-end pb-2"><Toggle checked={onlyMine} onChange={setOnlyMine} label="Hanya peserta bimbingan saya" /></div>
        )}
      </Card>

      {loading ? <Loading /> : error ? <ErrorState message={error} onRetry={reload} /> : !data?.length ? (
        <EmptyState icon={<Medal className="h-6 w-6" />} title="Belum ada data ranking" description="Ranking muncul setelah peserta menyelesaikan simulasi SKD lengkap." />
      ) : (
        <>
          <div className="mb-5 grid gap-4 sm:grid-cols-3">
            {data.slice(0, 3).map((r) => (
              <Card key={r.student_id} className={clsx("flex items-center gap-4", r.is_me && "ring-2 ring-royal")}>
                <div className={clsx("flex h-12 w-12 items-center justify-center rounded-2xl text-lg font-extrabold",
                  r.rank === 1 ? "bg-gold text-navy" : r.rank === 2 ? "bg-slate-200 text-navy" : "bg-amber-700/20 text-amber-800")}>#{r.rank}</div>
                <div className="min-w-0">
                  <div className="truncate font-bold text-navy">{r.full_name}</div>
                  <div className="text-sm text-slate-500">{r.best_total} poin · {r.attempts}× simulasi</div>
                </div>
              </Card>
            ))}
          </div>
          <Table>
            <thead><tr><Th>#</Th><Th>Nama peserta</Th><Th>Kelompok</Th><Th>Nilai total SKD</Th><Th>TWK</Th><Th>TIU</Th><Th>TKP</Th><Th>Jumlah simulasi</Th><Th>Nilai terbaik</Th></tr></thead>
            <tbody>
              {data.map((r) => (
                <tr key={r.student_id} className={clsx(r.is_me ? "bg-royal-50" : "hover:bg-slate-50")}>
                  <Td className="font-bold">{r.rank}</Td>
                  <Td className="font-semibold">{r.full_name} {r.is_me && <Badge tone="blue">Anda</Badge>}</Td>
                  <Td>{r.study_group ?? "–"}</Td>
                  <Td className="font-bold">{r.best_total}</Td>
                  <Td>{r.score_twk}</Td><Td>{r.score_tiu}</Td><Td>{r.score_tkp}</Td>
                  <Td>{r.attempts}</Td>
                  <Td className="text-xs">{fmtDate(r.best_at)}</Td>
                </tr>
              ))}
            </tbody>
          </Table>
        </>
      )}
    </div>
  );
}
