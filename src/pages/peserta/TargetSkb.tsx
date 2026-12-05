import { BookOpenCheck, Briefcase, Building2, CheckCircle2, ClipboardList, Clock, FileQuestion, Lightbulb, Pencil, PlayCircle, Target, Trophy } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useToast } from "@/components/Toast";
import { Alert, Badge, Button, Card, ConfirmDialog, ErrorState, Field, Input, Loading, PageHeader, ProgressBar, Select } from "@/components/ui";
import { aggregateCompetency } from "@/lib/analysis";
import { fmtDateTime } from "@/lib/format";
import { FORMASI_CONTOH, INSTANSI_SARAN, LAINNYA, PRIORITAS_INFO, prioritas, type SkbJabatan, type StudentTarget } from "@/lib/skb";
import { errorMessage, rpc, supabase } from "@/lib/supabase";
import type { ExamResult, StudentPackage } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";

type SkbResult = Pick<ExamResult, "id" | "package_id" | "total_score" | "max_score" | "finished_at" | "competency">;

export default function TargetSkb() {
  const toast = useToast();
  const navigate = useNavigate();
  const { data, loading, error, reload } = useAsync(async () => {
    const [student, jabatan, pkgMap, packages, results] = await Promise.all([
      supabase.from("students").select("id, target_instansi, target_jabatan, target_formasi, target_updated_at, is_netra, is_kdkmp_knmp").maybeSingle().then(unwrap),
      supabase.from("skb_jabatan").select("*").order("urutan").then(unwrap),
      supabase.from("exam_packages").select("id, jabatan_kode").eq("exam_kind", "SKB").not("jabatan_kode", "is", null).then(unwrap),
      rpc<StudentPackage[]>("list_student_packages"),
      supabase.from("exam_results").select("id, package_id, total_score, max_score, finished_at, competency").eq("exam_kind", "SKB").order("finished_at", { ascending: false }).then(unwrap),
    ]);
    return {
      student: student as StudentTarget | null,
      jabatan: jabatan as SkbJabatan[],
      pkgMap: pkgMap as { id: string; jabatan_kode: string }[],
      packages,
      results: results as SkbResult[],
    };
  }, []);

  const [editing, setEditing] = useState(false);
  const [instansi, setInstansi] = useState("");
  const [jab, setJab] = useState("");
  const [formasi, setFormasi] = useState("");
  const [saving, setSaving] = useState(false);
  const [confirm, setConfirm] = useState<StudentPackage | null>(null);
  const [starting, setStarting] = useState(false);

  useEffect(() => {
    if (!data?.student) return;
    setInstansi(data.student.target_instansi ?? "");
    setJab(data.student.target_jabatan ?? (data.student.target_updated_at ? LAINNYA : ""));
    setFormasi(data.student.target_formasi ?? "");
    setEditing(!data.student.target_updated_at);
  }, [data?.student]);

  const target = data?.student;
  const chosen = useMemo(() => data?.jabatan.find((j) => j.kode === (editing ? jab : target?.target_jabatan)) ?? null, [data, jab, editing, target]);
  const pkg = useMemo(() => {
    if (!data || !chosen) return null;
    const ids = data.pkgMap.filter((m) => m.jabatan_kode === chosen.kode).map((m) => m.id);
    return data.packages.find((p) => ids.includes(p.id)) ?? null;
  }, [data, chosen]);
  const myResults = useMemo(() => (data && pkg ? data.results.filter((r) => r.package_id === pkg.id) : []), [data, pkg]);
  const comp = useMemo(() => aggregateCompetency(myResults.slice(0, 3)), [myResults]);

  async function save() {
    if (!instansi.trim() || !jab) { toast("Isi instansi dan pilih jabatan terlebih dahulu.", "error"); return; }
    setSaving(true);
    try {
      await rpc("set_my_target", { p_instansi: instansi, p_jabatan: jab === LAINNYA ? "" : jab, p_formasi: formasi });
      toast("Target formasi disimpan.", "success");
      setEditing(false);
      reload();
    } catch (e) {
      toast(errorMessage(e), "error");
    } finally {
      setSaving(false);
    }
  }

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

  if (loading) return <Loading />;
  if (error) return <ErrorState message={error} onRetry={reload} />;
  if (!data?.student) return <Alert tone="warning">Halaman ini hanya untuk akun peserta.</Alert>;

  const showMap = !editing && target?.target_updated_at;
  const isOther = (editing ? jab : target?.target_jabatan ?? LAINNYA) === LAINNYA || (!editing && !target?.target_jabatan);
  const max = chosen ? chosen.jumlah_soal * 5 : 0;

  return (
    <div className="space-y-6">
      <PageHeader title="Target Formasi & Peta SKB" subtitle="Pilih instansi dan jabatan yang Anda incar, lalu lihat jenis tes SKB dan materi yang perlu difokuskan." />

      {/* ---------- Formulir target ---------- */}
      {editing ? (
        <Card>
          <h2 className="flex items-center gap-2 text-lg font-bold text-navy"><Target className="h-5 w-5 text-royal" /> Formasi yang Anda incar</h2>
          <div className="mt-4 grid gap-4 md:grid-cols-2">
            <Field label="Instansi" required hint="Ketik nama kementerian/lembaga atau pemerintah daerah.">
              <Input list="instansi-saran" value={instansi} onChange={(e) => setInstansi(e.target.value)} placeholder="Mis. Pemerintah Kabupaten Sleman" />
              <datalist id="instansi-saran">{INSTANSI_SARAN.map((i) => <option key={i} value={i} />)}</datalist>
            </Field>
            <Field label="Jabatan / formasi" required hint="Pilih jabatan sesuai pengumuman formasi.">
              <Select value={jab} onChange={(e) => setJab(e.target.value)}>
                <option value="">— Pilih jabatan —</option>
                {data.jabatan.map((j) => <option key={j.kode} value={j.kode}>{j.nama}</option>)}
                <option value={LAINNYA}>Jabatan lain (belum tersedia)</option>
              </Select>
            </Field>
            <Field label="Rincian formasi (opsional)" hint={FORMASI_CONTOH}>
              <Input value={formasi} onChange={(e) => setFormasi(e.target.value)} placeholder="Unit penempatan, lokasi, jenis kebutuhan" />
            </Field>
            {chosen && (
              <div className="rounded-xl bg-navy-50 p-4 text-sm text-navy">
                <p className="font-semibold">{chosen.nama}</p>
                <p className="mt-1 text-slate-600">{chosen.ringkasan}</p>
                <p className="mt-2 text-xs text-slate-500">Umumnya dibuka di: {chosen.instansi_umum.join("; ")}</p>
              </div>
            )}
          </div>
          <div className="mt-5 flex flex-wrap gap-3">
            <Button loading={saving} onClick={save} icon={<CheckCircle2 className="h-4 w-4" />}>Simpan & lihat peta SKB</Button>
            {target?.target_updated_at && <Button variant="outline" onClick={() => setEditing(false)}>Batal</Button>}
          </div>
        </Card>
      ) : (
        <Card className="flex flex-wrap items-center justify-between gap-4">
          <div className="flex items-start gap-3">
            <span className="grid h-11 w-11 shrink-0 place-items-center rounded-xl bg-navy text-gold"><Target className="h-5 w-5" /></span>
            <div>
              <p className="text-xs font-semibold uppercase tracking-wide text-slate-500">Target Anda</p>
              <p className="text-lg font-bold text-navy">{chosen?.nama ?? "Jabatan lain"}</p>
              <p className="text-sm text-slate-600"><Building2 className="mr-1 inline h-4 w-4 text-royal" />{target?.target_instansi}{target?.target_formasi ? ` · ${target.target_formasi}` : ""}</p>
              {target?.target_updated_at && <p className="mt-1 text-xs text-slate-400">Diperbarui {fmtDateTime(target.target_updated_at)}</p>}
            </div>
          </div>
          <Button variant="outline" icon={<Pencil className="h-4 w-4" />} onClick={() => setEditing(true)}>Ubah target</Button>
        </Card>
      )}

      {/* ---------- Jabatan belum tersedia ---------- */}
      {showMap && isOther && (
        <Alert tone="info">
          <p className="font-semibold">Materi SKB disusun oleh instansi pembina jabatan Anda.</p>
          <p className="mt-1">Sesuai KepmenPANRB 674/2026, materi SKB jabatan fungsional disusun instansi pembinanya. Jabatan pelaksana memakai soal dari instansi teknis atau soal jabatan fungsional yang satu rumpun.
            Untuk sementara, pilih jabatan terdekat dari daftar agar dapat berlatih, misalnya Pranata Komputer untuk formasi TI atau Analis Pengelolaan Keuangan APBN untuk formasi keuangan.</p>
        </Alert>
      )}

      {/* ---------- Peta SKB ---------- */}
      {showMap && chosen && (
        <>
          <Card>
            <h2 className="flex items-center gap-2 text-lg font-bold text-navy"><ClipboardList className="h-5 w-5 text-royal" /> Jenis tes SKB untuk jabatan ini</h2>
            <div className="mt-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
              <MapStat icon={<FileQuestion className="h-5 w-5" />} label="Jumlah soal" value={`${chosen.jumlah_soal} soal`}
                note={chosen.dominan_hitung ? "Materi dominan perhitungan" : "Materi tidak dominan perhitungan"} />
              <MapStat icon={<Clock className="h-5 w-5" />} label="Waktu" value="90 menit" note="120 menit bagi disabilitas netra pada kebutuhan khusus disabilitas" />
              <MapStat icon={<Trophy className="h-5 w-5" />} label="Penilaian" value={`Maks. ${max}`} note="Benar 5, salah atau kosong 0" />
              <MapStat icon={<Briefcase className="h-5 w-5" />} label="Penyusun materi" value={chosen.pembina} note="Instansi pembina jabatan" />
            </div>
            <p className="mt-4 text-sm text-slate-600">
              SKB dilaksanakan dengan sistem <strong>CAT BKN</strong> untuk menilai kesesuaian kompetensi bidang Anda dengan kebutuhan jabatan.
              {target?.is_kdkmp_knmp && " Sebagai peserta seleksi SDM KDKMP/KNMP, Anda mendapat tambahan nilai 10% dari nilai maksimal SKB bila nilai TPK ≥ 120 (nilai akhir tidak melebihi nilai maksimal)."}
            </p>
            <p className="mt-2 text-xs text-slate-500">Dasar: KepmenPANRB Nomor 674 Tahun 2026, Lampiran I huruf G. Jadwal, lokasi, dan ketentuan teknis lain mengikuti pengumuman resmi instansi yang Anda lamar.</p>
          </Card>

          <Card>
            <div className="flex flex-wrap items-center justify-between gap-2">
              <h2 className="flex items-center gap-2 text-lg font-bold text-navy"><BookOpenCheck className="h-5 w-5 text-royal" /> Fokus materi yang paling relevan</h2>
              <Badge tone={comp.length ? "green" : "slate"}>{comp.length ? "Berdasarkan hasil simulasi SKB Anda" : "Berdasarkan porsi soal"}</Badge>
            </div>
            <p className="mt-1 text-sm text-slate-500">
              {comp.length ? "Urutan prioritas dihitung dari nilai Anda per materi pada simulasi SKB jabatan ini." : "Kerjakan simulasi SKB jabatan ini agar prioritas dihitung dari kemampuan Anda sendiri."}
            </p>
            <div className="mt-4 space-y-3">
              {[...chosen.materi]
                .map((m) => {
                  const c = comp.find((x) => x.materi === m.nama);
                  const pct = c ? Math.round(c.percent) : null;
                  return { m, pct, pr: prioritas(m.porsi, chosen.jumlah_soal, pct) };
                })
                .sort((a, b) => (a.pct ?? 999) - (b.pct ?? 999) || b.m.porsi - a.m.porsi)
                .map(({ m, pct, pr }) => (
                  <div key={m.nama} className="rounded-xl border border-slate-200 p-4">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <p className="font-semibold text-navy">{m.nama}</p>
                      <div className="flex items-center gap-2">
                        <Badge tone="navy">{m.porsi} soal · {Math.round((m.porsi / chosen.jumlah_soal) * 100)}%</Badge>
                        <Badge tone={PRIORITAS_INFO[pr].tone}>{PRIORITAS_INFO[pr].label}</Badge>
                      </div>
                    </div>
                    {pct !== null && (
                      <div className="mt-2 flex items-center gap-3">
                        <div className="flex-1"><ProgressBar value={pct} max={100} tone={pct < 65 ? "red" : pct < 80 ? "gold" : "green"} /></div>
                        <span className="w-12 text-right text-sm font-semibold text-navy">{pct}%</span>
                      </div>
                    )}
                    <div className="mt-2 flex flex-wrap gap-1.5">
                      {m.topik.map((t) => <span key={t} className="rounded-full bg-slate-100 px-2.5 py-0.5 text-xs text-slate-600">{t}</span>)}
                    </div>
                  </div>
                ))}
            </div>
          </Card>

          <div className="grid gap-6 lg:grid-cols-2">
            <Card>
              <h2 className="flex items-center gap-2 text-lg font-bold text-navy"><Lightbulb className="h-5 w-5 text-gold" /> Strategi belajar</h2>
              <ul className="mt-3 space-y-2 text-sm text-slate-700">
                {chosen.tips.map((t) => <li key={t} className="flex gap-2"><CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-emerald-600" />{t}</li>)}
              </ul>
            </Card>
            <Card className="flex flex-col">
              <h2 className="flex items-center gap-2 text-lg font-bold text-navy"><PlayCircle className="h-5 w-5 text-royal" /> Simulasi SKB {chosen.nama.replace(" Ahli Pertama", "")}</h2>
              {pkg ? (
                <>
                  <p className="mt-2 text-sm text-slate-600">{pkg.question_count} soal · {pkg.duration_minutes} menit · {pkg.attempts}× dikerjakan{pkg.best_score !== null && pkg.best_score !== undefined ? ` · terbaik ${pkg.best_score}/${max}` : ""}</p>
                  {myResults[0] && (
                    <Link className="mt-2 text-sm font-semibold text-royal hover:underline" to={`/peserta/hasil/${myResults[0].id}?tab=analisis`}>
                      Lihat analisis hasil terakhir ({myResults[0].total_score}/{myResults[0].max_score})
                    </Link>
                  )}
                  <div className="mt-auto pt-4">
                    {pkg.running_session_id ? (
                      <Button variant="gold" className="w-full" onClick={() => navigate(`/ujian/${pkg.running_session_id}`)}>Lanjutkan ujian yang berjalan</Button>
                    ) : (
                      <Button className="w-full" icon={<PlayCircle className="h-4 w-4" />} onClick={() => setConfirm(pkg)}>{pkg.attempts ? "Kerjakan lagi" : "Mulai simulasi SKB"}</Button>
                    )}
                  </div>
                </>
              ) : (
                <p className="mt-2 text-sm text-slate-500">Paket simulasi untuk jabatan ini belum diterbitkan admin.</p>
              )}
            </Card>
          </div>
        </>
      )}

      <ConfirmDialog
        open={!!confirm}
        title="Mulai simulasi SKB?"
        loading={starting}
        confirmLabel="Mulai sekarang"
        onClose={() => setConfirm(null)}
        onConfirm={() => confirm && start(confirm)}
        message={confirm && (
          <ul className="list-disc space-y-1 pl-5">
            <li>{confirm.question_count} soal, waktu {confirm.duration_minutes} menit dihitung mundur oleh server.</li>
            <li>Benar 5, salah atau kosong 0. Jawaban tersimpan otomatis.</li>
            <li>Setelah selesai, Anda mendapat pembahasan dan analisis per materi.</li>
          </ul>
        )}
      />
    </div>
  );
}

function MapStat({ icon, label, value, note }: { icon: React.ReactNode; label: string; value: string; note: string }) {
  return (
    <div className="rounded-xl border border-slate-200 bg-slate-50 p-4">
      <div className="flex items-center gap-2 text-royal">{icon}<span className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</span></div>
      <p className="mt-1 text-base font-bold text-navy">{value}</p>
      <p className="text-xs text-slate-500">{note}</p>
    </div>
  );
}
