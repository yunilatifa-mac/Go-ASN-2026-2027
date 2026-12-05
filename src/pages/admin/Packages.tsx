import { Copy, ListChecks, Pencil, Plus, Trash2 } from "lucide-react";
import { useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useToast } from "@/components/Toast";
import {
  Alert, Badge, Button, ConfirmDialog, EmptyState, ErrorState, Field, Input, Loading, Modal, PageHeader, Select, Table, Td, Textarea, Th, Toggle,
} from "@/components/ui";
import { NEED_LABELS, NEED_TYPES } from "@/lib/format";
import { errorMessage, rpc, supabase } from "@/lib/supabase";
import type { ExamCategory, ExamKind, ExamPackage, ExamRule, NeedType, PackageMode } from "@/lib/types";
import { unwrap, useAsync } from "@/lib/useAsync";

type Row = ExamPackage & { package_questions: { count: number }[]; exam_categories: { name: string } | null };

export default function AdminPackages() {
  const toast = useToast();
  const navigate = useNavigate();
  const [edit, setEdit] = useState<ExamPackage | "new" | null>(null);
  const [del, setDel] = useState<Row | null>(null);
  const [busy, setBusy] = useState(false);
  const { data, loading, error, reload } = useAsync(async () => {
    const [pkgs, cats, rules] = await Promise.all([
      supabase.from("exam_packages").select("*, package_questions(count), exam_categories(name)").order("created_at", { ascending: false }).then(unwrap),
      supabase.from("exam_categories").select("*").order("sort_order").then(unwrap),
      supabase.from("exam_rules").select("*").then(unwrap),
    ]);
    return { pkgs: pkgs as unknown as Row[], cats: cats as ExamCategory[], rules: rules as ExamRule[] };
  }, []);

  async function togglePublish(p: Row, v: boolean) {
    setBusy(true);
    try {
      if (v) {
        const problems = await rpc<string[]>("validate_package", { p_package_id: p.id });
        if (problems.length) { toast(`Belum dapat diterbitkan: ${problems.slice(0, 3).join("; ")}`, "error"); return; }
      }
      unwrap(await supabase.from("exam_packages").update({ is_published: v }).eq("id", p.id));
      toast(v ? "Paket diterbitkan" : "Paket ditarik dari peserta");
      reload();
    } catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  async function duplicate(p: Row) {
    setBusy(true);
    try {
      const { id: _id, created_at: _c, package_questions: _pq, exam_categories: _ec, ...rest } = p;
      void _id; void _c; void _pq; void _ec;
      const copy = unwrap(await supabase.from("exam_packages").insert({ ...rest, title: `${p.title} (salinan)`, is_published: false }).select("id").single()) as { id: string };
      const qs = unwrap(await supabase.from("package_questions").select("question_id, position").eq("package_id", p.id)) as { question_id: string; position: number }[];
      if (qs.length) unwrap(await supabase.from("package_questions").insert(qs.map((q) => ({ ...q, package_id: copy.id }))));
      toast("Paket disalin");
      navigate(`/admin/paket/${copy.id}`);
    } catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  return (
    <div>
      <PageHeader title="Paket Soal" subtitle="Kelola paket simulasi SKD, latihan per materi, dan paket SKB."
        actions={<Button icon={<Plus className="h-4 w-4" />} onClick={() => setEdit("new")}>Buat paket</Button>} />
      {loading ? <Loading /> : error ? <ErrorState message={error} onRetry={reload} /> : !data!.pkgs.length ? (
        <EmptyState title="Belum ada paket" action={<Button onClick={() => setEdit("new")}>Buat paket</Button>} />
      ) : (
        <Table>
          <thead><tr><Th>Paket</Th><Th>Jenis</Th><Th>Kebutuhan</Th><Th>Soal</Th><Th>Durasi</Th><Th>Terbit</Th><Th>Aksi</Th></tr></thead>
          <tbody>
            {data!.pkgs.map((p) => (
              <tr key={p.id} className="hover:bg-slate-50">
                <Td><Link to={`/admin/paket/${p.id}`} className="font-semibold hover:text-royal">{p.title}</Link>
                  <div className="text-xs text-slate-500">{p.exam_categories?.name}</div></Td>
                <Td><Badge tone={p.exam_kind === "SKD" ? "blue" : "green"}>{p.exam_kind}</Badge> <Badge tone="slate">{p.mode}</Badge>
                  {p.apply_tpk_bonus && <Badge tone="gold" className="ml-1">Bonus TPK</Badge>}</Td>
                <Td className="text-sm">{p.exam_kind === "SKD" ? NEED_LABELS[p.need_type] : p.need_type === "disabilitas" ? "Disabilitas" : "–"}</Td>
                <Td>{p.package_questions?.[0]?.count ?? 0}{p.exam_kind === "SKB" && p.skb_question_count ? ` / ${p.skb_question_count}` : p.exam_kind === "SKD" && p.mode === "simulasi" ? " / 110" : ""}</Td>
                <Td className="text-sm">{p.duration_minutes} mnt{p.duration_netra_minutes ? <span className="text-xs text-slate-500"> (netra {p.duration_netra_minutes})</span> : null}</Td>
                <Td><Toggle checked={p.is_published} disabled={busy} onChange={(v) => togglePublish(p, v)} /></Td>
                <Td>
                  <div className="flex gap-1">
                    <Link to={`/admin/paket/${p.id}`}><Button size="sm" variant="ghost" title="Atur soal"><ListChecks className="h-4 w-4" /></Button></Link>
                    <Button size="sm" variant="ghost" title="Ubah" onClick={() => setEdit(p)}><Pencil className="h-4 w-4" /></Button>
                    <Button size="sm" variant="ghost" title="Salin" disabled={busy} onClick={() => duplicate(p)}><Copy className="h-4 w-4" /></Button>
                    <Button size="sm" variant="ghost" title="Hapus" className="text-red-600" onClick={() => setDel(p)}><Trash2 className="h-4 w-4" /></Button>
                  </div>
                </Td>
              </tr>
            ))}
          </tbody>
        </Table>
      )}
      {edit && data && <PackageForm pkg={edit === "new" ? null : edit} cats={data.cats} rules={data.rules}
        onClose={() => setEdit(null)} onSaved={(id, isNew) => { setEdit(null); if (isNew) navigate(`/admin/paket/${id}`); else reload(); }} />}
      <ConfirmDialog open={!!del} tone="danger" title="Hapus paket?" confirmLabel="Hapus" loading={busy}
        message={<>Paket <strong>{del?.title}</strong> beserta seluruh sesi dan hasil ujiannya akan dihapus. Soal di bank soal tidak ikut terhapus.</>}
        onClose={() => setDel(null)}
        onConfirm={async () => {
          setBusy(true);
          try { unwrap(await supabase.from("exam_packages").delete().eq("id", del!.id)); toast("Paket dihapus"); setDel(null); reload(); }
          catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
        }} />
    </div>
  );
}

export function PackageForm({ pkg, cats, rules, onClose, onSaved }: {
  pkg: ExamPackage | null; cats: ExamCategory[]; rules: ExamRule[]; onClose: () => void; onSaved: (id: string, isNew: boolean) => void;
}) {
  const ruleOf = (k: ExamKind) => rules.find((r) => r.exam_kind === k);
  const [f, setF] = useState({
    title: pkg?.title ?? "", description: pkg?.description ?? "", exam_kind: (pkg?.exam_kind ?? "SKD") as ExamKind,
    category_id: pkg?.category_id ?? cats.find((c) => c.code === "SKD")?.id ?? "", mode: (pkg?.mode ?? "simulasi") as PackageMode,
    need_type: (pkg?.need_type ?? "umum") as NeedType,
    duration_minutes: pkg?.duration_minutes ?? ruleOf("SKD")?.duration_minutes ?? 100,
    duration_netra_minutes: pkg?.duration_netra_minutes ?? ruleOf("SKD")?.duration_netra_minutes ?? 130,
    skb_question_count: pkg?.skb_question_count ?? 100, apply_tpk_bonus: pkg?.apply_tpk_bonus ?? false,
    shuffle_questions: pkg?.shuffle_questions ?? true, show_review: pkg?.show_review ?? true,
    jabatan_kode: (pkg as { jabatan_kode?: string | null } | null)?.jabatan_kode ?? "",
  });
  const { data: jabatanList } = useAsync(async () => unwrap(await supabase.from("skb_jabatan").select("kode, nama, jumlah_soal").order("urutan")) as { kode: string; nama: string; jumlah_soal: number }[], []);
  const [saving, setSaving] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const set = <K extends keyof typeof f>(k: K, v: (typeof f)[K]) => setF((s) => ({ ...s, [k]: v }));
  const official = f.mode === "simulasi" ? ruleOf(f.exam_kind) : undefined;
  const deviates = official && (f.duration_minutes !== official.duration_minutes || f.duration_netra_minutes !== official.duration_netra_minutes);

  function changeKind(k: ExamKind) {
    const r = ruleOf(k);
    setF((s) => ({
      ...s, exam_kind: k, apply_tpk_bonus: k === "SKB" ? s.apply_tpk_bonus : false,
      category_id: cats.find((c) => c.exam_kind === k)?.id ?? "",
      duration_minutes: r?.duration_minutes ?? s.duration_minutes, duration_netra_minutes: r?.duration_netra_minutes ?? s.duration_netra_minutes,
    }));
  }

  async function save() {
    if (f.title.trim().length < 3) { setErr("Judul paket minimal 3 karakter."); return; }
    if (f.duration_minutes < 1 || f.duration_minutes > 600) { setErr("Durasi 1–600 menit."); return; }
    setSaving(true); setErr(null);
    const row = {
      ...f, title: f.title.trim(), description: f.description || null, category_id: f.category_id || null,
      skb_question_count: f.exam_kind === "SKB" ? f.skb_question_count : null,
      jabatan_kode: f.exam_kind === "SKB" && f.jabatan_kode ? f.jabatan_kode : null,
      duration_netra_minutes: f.duration_netra_minutes || null,
    };
    try {
      if (pkg) {
        unwrap(await supabase.from("exam_packages").update(row).eq("id", pkg.id));
        onSaved(pkg.id, false);
      } else {
        const r = unwrap(await supabase.from("exam_packages").insert(row).select("id").single()) as { id: string };
        onSaved(r.id, true);
      }
    } catch (e) { setErr(errorMessage(e)); } finally { setSaving(false); }
  }

  return (
    <Modal open onClose={onClose} title={pkg ? "Ubah paket" : "Buat paket"} size="lg"
      footer={<><Button variant="outline" onClick={onClose}>Batal</Button><Button onClick={save} loading={saving}>{pkg ? "Simpan" : "Buat & pilih soal"}</Button></>}>
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Judul paket" required><Input value={f.title} onChange={(e) => set("title", e.target.value)} /></Field>
        <Field label="Jenis ujian">
          <Select value={f.exam_kind} onChange={(e) => changeKind(e.target.value as ExamKind)} disabled={!!pkg}>
            <option value="SKD">SKD (TWK, TIU, TKP)</option><option value="SKB">SKB (kompetensi bidang)</option>
          </Select>
        </Field>
        <Field label="Mode">
          <Select value={f.mode} onChange={(e) => set("mode", e.target.value as PackageMode)}>
            <option value="simulasi">Simulasi lengkap (jumlah soal sesuai ketentuan)</option>
            <option value="latihan">Latihan per materi (jumlah bebas, tanpa ambang batas)</option>
          </Select>
        </Field>
        <Field label="Kategori paket">
          <Select value={f.category_id} onChange={(e) => set("category_id", e.target.value)}>
            {cats.filter((c) => c.exam_kind === f.exam_kind).map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
          </Select>
        </Field>
        <Field label="Jenis kebutuhan" hint={f.exam_kind === "SKD" ? "Menentukan ambang batas yang dipakai pada hasil." : "Menentukan durasi khusus netra (kebutuhan disabilitas)."}>
          <Select value={f.need_type} onChange={(e) => set("need_type", e.target.value as NeedType)}>
            {NEED_TYPES.map((n) => <option key={n} value={n}>{NEED_LABELS[n]}</option>)}
          </Select>
        </Field>
        {f.exam_kind === "SKB" && (
          <Field label="Jumlah soal SKB">
            <Select value={f.skb_question_count} onChange={(e) => set("skb_question_count", Number(e.target.value) as 80 | 100)}>
              <option value={80}>80 soal – materi dominan operasi perhitungan (maks. 400)</option>
              <option value={100}>100 soal – tidak dominan perhitungan (maks. 500)</option>
            </Select>
          </Field>
        )}
        {f.exam_kind === "SKB" && (
          <Field label="Jabatan sasaran" hint="Paket ini ditampilkan di Peta SKB peserta yang mengincar jabatan tersebut.">
            <Select value={f.jabatan_kode} onChange={(e) => {
              const j = jabatanList?.find((x) => x.kode === e.target.value);
              setF((s) => ({ ...s, jabatan_kode: e.target.value, skb_question_count: (j?.jumlah_soal as 80 | 100) ?? s.skb_question_count }));
            }}>
              <option value="">— Umum / tanpa jabatan —</option>
              {(jabatanList ?? []).map((j) => <option key={j.kode} value={j.kode}>{j.nama}</option>)}
            </Select>
          </Field>
        )}
        <Field label="Durasi (menit)" required><Input type="number" min={1} max={600} value={f.duration_minutes} onChange={(e) => set("duration_minutes", Number(e.target.value))} /></Field>
        <Field label="Durasi netra (menit)" hint="Berlaku bagi peserta netra pada paket kebutuhan penyandang disabilitas.">
          <Input type="number" min={1} max={600} value={f.duration_netra_minutes ?? ""} onChange={(e) => set("duration_netra_minutes", Number(e.target.value))} />
        </Field>
        <Field label="Deskripsi"><Textarea value={f.description} onChange={(e) => set("description", e.target.value)} className="min-h-[70px]" /></Field>
        <div className="space-y-3 pt-6">
          <Toggle checked={f.shuffle_questions} onChange={(v) => set("shuffle_questions", v)} label="Acak urutan soal per subtes" />
          <Toggle checked={f.show_review} onChange={(v) => set("show_review", v)} label="Tampilkan pembahasan kepada peserta" />
          {f.exam_kind === "SKB" && <Toggle checked={f.apply_tpk_bonus} onChange={(v) => set("apply_tpk_bonus", v)} label="Terapkan penambahan nilai TPK (KDKMP/KNMP)" />}
        </div>
      </div>
      {deviates && <Alert tone="warning" className="mt-4">Durasi berbeda dari ketentuan resmi ({official!.duration_minutes} menit / netra {official!.duration_netra_minutes} menit, {official!.regulation_ref}). Pastikan perubahan ini sah.</Alert>}
      {err && <Alert tone="error" className="mt-4">{err}</Alert>}
    </Modal>
  );
}
