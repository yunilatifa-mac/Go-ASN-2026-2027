import { Clock, FileQuestion, PlayCircle, RotateCcw, Trophy } from "lucide-react";
import { useMemo, useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useToast } from "@/components/Toast";
import { Badge, Button, Card, ConfirmDialog, EmptyState, ErrorState, Loading, PageHeader, Tabs } from "@/components/ui";
import { NEED_LABELS } from "@/lib/format";
import { errorMessage, rpc, supabase } from "@/lib/supabase";
import type { StudentPackage } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";

type Filter = "skd" | "latihan" | "skb";

export default function PesertaPackages() {
  const navigate = useNavigate();
  const toast = useToast();
  const [filter, setFilter] = useState<Filter>("skd");
  const [confirm, setConfirm] = useState<StudentPackage | null>(null);
  const [starting, setStarting] = useState(false);
  const { data, loading, error, reload } = useAsync(() => rpc<StudentPackage[]>("list_student_packages"), []);
  const { data: tgt } = useAsync(async () => {
    const [st, pk] = await Promise.all([
      supabase.from("students").select("target_jabatan").maybeSingle().then(unwrap),
      supabase.from("exam_packages").select("id, jabatan_kode").not("jabatan_kode", "is", null).then(unwrap),
    ]);
    const kode = (st as { target_jabatan: string | null } | null)?.target_jabatan;
    return new Set(((pk ?? []) as { id: string; jabatan_kode: string }[]).filter((x) => kode && x.jabatan_kode === kode).map((x) => x.id));
  }, []);
  const isTarget = (id: string) => tgt?.has(id) ?? false;

  const list = useMemo(() => (data ?? []).filter((p) =>
    filter === "skb" ? p.exam_kind === "SKB" : filter === "latihan" ? p.exam_kind === "SKD" && p.mode === "latihan" : p.exam_kind === "SKD" && p.mode === "simulasi",
  ).sort((a, b) => Number(isTarget(b.id)) - Number(isTarget(a.id)) || a.title.localeCompare(b.title, "id", { numeric: true })),
  // eslint-disable-next-line react-hooks/exhaustive-deps
  [data, filter, tgt]);

  async function start(p: StudentPackage) {
    setStarting(true);
    try {
      const sid = await rpc<string>("start_exam", { p_package_id: p.id });
      navigate(`/ujian/${sid}`);
    } catch (e) {
      toast(errorMessage(e), "error");
    } finally {
      setStarting(false);
      setConfirm(null);
    }
  }

  return (
    <div>
      <PageHeader title="Paket Latihan" subtitle="Pilih simulasi CAT SKD, latihan per materi, atau simulasi SKB." />
      {filter === "skb" && (
        <p className="-mt-2 mb-4 text-sm text-slate-600">Belum tahu paket SKB mana yang sesuai? <Link to="/peserta/target" className="font-semibold text-royal hover:underline">Tentukan target formasi Anda</Link> untuk melihat peta SKB.</p>
      )}
      <Tabs<Filter> value={filter} onChange={setFilter} items={[
        { value: "skd", label: "Simulasi CAT SKD" }, { value: "latihan", label: "Latihan per Materi" }, { value: "skb", label: "Simulasi CAT SKB" },
      ]} />

      <div className="mt-6">
        {loading ? <Loading /> : error ? <ErrorState message={error} onRetry={reload} /> : list.length === 0 ? (
          <EmptyState title="Belum ada paket" description="Admin belum menerbitkan paket untuk kategori ini." />
        ) : (
          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
            {list.map((p) => (
              <Card key={p.id} className="flex flex-col">
                <div className="flex flex-wrap items-center gap-2">
                  <Badge tone={p.exam_kind === "SKD" ? "blue" : "green"}>{p.exam_kind}</Badge>
                  <Badge tone="slate">{p.mode === "simulasi" ? "Simulasi" : "Latihan"}</Badge>
                  {p.exam_kind === "SKD" && p.mode === "simulasi" && <Badge tone="gold">Kebutuhan {NEED_LABELS[p.need_type]}</Badge>}
                  {p.category && p.exam_kind === "SKB" && <Badge tone="navy">{p.category}</Badge>}
                  {isTarget(p.id) && <Badge tone="gold">Sesuai target Anda</Badge>}
                </div>
                <h3 className="mt-3 text-lg font-bold text-navy">{p.title}</h3>
                {p.description && <p className="mt-1 text-sm text-slate-500">{p.description}</p>}
                <div className="mt-4 grid grid-cols-2 gap-2 text-sm text-slate-600">
                  <span className="flex items-center gap-1.5"><FileQuestion className="h-4 w-4 text-royal" /> {p.question_count} soal</span>
                  <span className="flex items-center gap-1.5"><Clock className="h-4 w-4 text-royal" /> {p.duration_minutes} menit</span>
                  <span className="flex items-center gap-1.5"><RotateCcw className="h-4 w-4 text-royal" /> {p.attempts}× dikerjakan</span>
                  <span className="flex items-center gap-1.5"><Trophy className="h-4 w-4 text-gold" /> Terbaik {p.best_score ?? "–"}{p.max_score ? `/${p.max_score}` : ""}</span>
                </div>
                {p.subtests?.length > 0 && <p className="mt-2 text-xs text-slate-400">Materi: {p.subtests.join(", ")}</p>}
                <div className="mt-auto pt-5">
                  {p.running_session_id ? (
                    <Button variant="gold" className="w-full" icon={<PlayCircle className="h-4 w-4" />} onClick={() => navigate(`/ujian/${p.running_session_id}`)}>
                      Lanjutkan ujian yang berjalan
                    </Button>
                  ) : (
                    <Button className="w-full" icon={<PlayCircle className="h-4 w-4" />} onClick={() => setConfirm(p)}>
                      {p.attempts > 0 ? "Kerjakan lagi" : "Mulai"}
                    </Button>
                  )}
                </div>
              </Card>
            ))}
          </div>
        )}
      </div>

      <ConfirmDialog
        open={!!confirm}
        title="Mulai ujian?"
        loading={starting}
        confirmLabel="Mulai sekarang"
        onClose={() => setConfirm(null)}
        onConfirm={() => confirm && start(confirm)}
        message={confirm && (
          <div className="space-y-2">
            <p><strong>{confirm.title}</strong></p>
            <ul className="list-disc space-y-1 pl-5">
              <li>{confirm.question_count} soal, waktu {confirm.duration_minutes} menit dihitung mundur oleh server.</li>
              <li>Jawaban tersimpan otomatis dan dapat diubah sebelum waktu habis.</li>
              <li>Ujian berakhir otomatis ketika waktu habis. Bila koneksi terputus, buka kembali paket ini untuk melanjutkan.</li>
              {confirm.exam_kind === "SKD" && <li>TWK & TIU: benar 5, salah/kosong 0. TKP: bobot 1–5, kosong 0.</li>}
              {confirm.exam_kind === "SKB" && <li>SKB: benar 5, salah/kosong 0.</li>}
            </ul>
          </div>
        )}
      />
    </div>
  );
}
