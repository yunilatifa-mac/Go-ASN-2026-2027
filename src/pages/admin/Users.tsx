import { Copy, Download, KeyRound, Pencil, Plus, RefreshCcw, Search, Trash2, Upload } from "lucide-react";
import { useMemo, useState } from "react";
import { Link } from "react-router-dom";
import { useToast } from "@/components/Toast";
import {
  Alert, Badge, Button, ConfirmDialog, EmptyState, ErrorState, Field, Input, Loading, Modal, PageHeader, Select, Table, Tabs, Td, Th, Toggle,
} from "@/components/ui";
import { downloadCsv, parseCsvFile, today } from "@/lib/csv";
import { fmtDate, fmtDateTime } from "@/lib/format";
import { adminUsers, errorMessage, supabase } from "@/lib/supabase";
import { unwrap, useAsync } from "@/lib/useAsync";
import { SharedCodesPanel, type SharedCode } from "./SharedCodes";

interface TeacherRow {
  id: string; user_id: string; institution: string | null; specialty: string | null;
  profiles: { full_name: string; email: string | null; phone: string | null } | null;
}
interface StudentRow {
  id: string; user_id: string; teacher_id: string | null; participant_number: string | null; study_group: string | null;
  is_netra: boolean; is_kdkmp_knmp: boolean; tpk_score: number | null; created_at: string;
  profiles: { full_name: string; phone: string | null } | null;
  access_codes: { code: string; is_active: boolean; expires_at: string | null; last_used_at: string | null } | null;
  registration_code_id: string | null;
}

type TabKey = "peserta" | "guru" | "bersama";

export default function AdminUsers() {
  const toast = useToast();
  const [tab, setTab] = useState<TabKey>("peserta");
  const [search, setSearch] = useState("");
  const [teacherFilter, setTeacherFilter] = useState("");
  const [editStudent, setEditStudent] = useState<StudentRow | "new" | null>(null);
  const [editTeacher, setEditTeacher] = useState<TeacherRow | "new" | null>(null);
  const [bulkOpen, setBulkOpen] = useState(false);
  const [toDelete, setToDelete] = useState<{ user_id: string; name: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [newCode, setNewCode] = useState<{ name: string; code: string } | null>(null);

  const { data, loading, error, reload } = useAsync(async () => {
    const [teachers, students, regcodes] = await Promise.all([
      supabase.from("teachers").select("id, user_id, institution, specialty, profiles(full_name, email, phone)").then(unwrap),
      supabase.from("students").select("id, user_id, teacher_id, participant_number, study_group, is_netra, is_kdkmp_knmp, tpk_score, created_at, registration_code_id, profiles(full_name, phone), access_codes(code, is_active, expires_at, last_used_at)").order("created_at", { ascending: false }).then(unwrap),
      supabase.from("registration_codes").select("*").order("created_at", { ascending: false }).then(unwrap),
    ]);
    return { teachers: teachers as unknown as TeacherRow[], students: students as unknown as StudentRow[], regcodes: regcodes as SharedCode[] };
  }, []);

  const sharedCode = (id: string | null) => (id ? data?.regcodes.find((c) => c.id === id)?.code ?? null : null);
  const teacherName = (id: string | null) => data?.teachers.find((t) => t.id === id)?.profiles?.full_name ?? "–";
  const students = useMemo(() => (data?.students ?? []).filter((s) => {
    const q = search.toLowerCase();
    if (teacherFilter && (teacherFilter === "none" ? s.teacher_id : s.teacher_id !== teacherFilter)) return false;
    return !q || (s.profiles?.full_name ?? "").toLowerCase().includes(q) || (s.participant_number ?? "").toLowerCase().includes(q)
      || (s.study_group ?? "").toLowerCase().includes(q) || (s.access_codes?.code ?? "").toLowerCase().includes(q);
  }), [data, search, teacherFilter]);
  const teachers = useMemo(() => (data?.teachers ?? []).filter((t) =>
    !search || (t.profiles?.full_name ?? "").toLowerCase().includes(search.toLowerCase()) || (t.profiles?.email ?? "").includes(search.toLowerCase())), [data, search]);

  async function act(fn: () => Promise<unknown>, okMsg: string) {
    setBusy(true);
    try { await fn(); toast(okMsg); await reload(); } catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  const exportCodes = () => downloadCsv(`kode-akses-peserta-${today()}`, students.map((s) => ({
    Nama: s.profiles?.full_name, "No. peserta": s.participant_number ?? "", Kelompok: s.study_group ?? "", Guru: teacherName(s.teacher_id),
    "Kode akses": s.access_codes?.code ?? "", Status: s.access_codes?.is_active ? "Aktif" : "Nonaktif", "Berlaku sampai": s.access_codes?.expires_at ? fmtDate(s.access_codes.expires_at) : "",
  })));

  return (
    <div>
      <PageHeader title="Pengguna & Kode Akses" subtitle="Kelola akun peserta, guru/mentor, dan kode akses login peserta."
        actions={tab === "peserta" ? <>
          <Button variant="outline" icon={<Download className="h-4 w-4" />} onClick={exportCodes} disabled={!students.length}>Unduh kode akses</Button>
          <Button variant="outline" icon={<Upload className="h-4 w-4" />} onClick={() => setBulkOpen(true)}>Impor peserta</Button>
          <Button icon={<Plus className="h-4 w-4" />} onClick={() => setEditStudent("new")}>Tambah peserta</Button>
        </> : tab === "guru" ? <Button icon={<Plus className="h-4 w-4" />} onClick={() => setEditTeacher("new")}>Tambah guru</Button> : null} />

      <div className="mb-4 flex flex-wrap items-center gap-3">
        <Tabs<TabKey> value={tab} onChange={setTab} items={[
          { value: "peserta", label: `Peserta (${data?.students.length ?? 0})` }, { value: "guru", label: `Guru (${data?.teachers.length ?? 0})` },
          { value: "bersama", label: `Kode bersama (${data?.regcodes.length ?? 0})` },
        ]} />
        <div className="relative w-full max-w-xs">
          <Search className="pointer-events-none absolute left-3 top-3 h-4 w-4 text-slate-400" />
          <Input className="pl-9" placeholder="Cari…" value={search} onChange={(e) => setSearch(e.target.value)} />
        </div>
        {tab === "peserta" && (
          <Select className="!w-auto" value={teacherFilter} onChange={(e) => setTeacherFilter(e.target.value)}>
            <option value="">Semua guru</option>
            <option value="none">Tanpa guru</option>
            {data?.teachers.map((t) => <option key={t.id} value={t.id}>{t.profiles?.full_name}</option>)}
          </Select>
        )}
      </div>

      {loading ? <Loading /> : error ? <ErrorState message={error} onRetry={reload} /> : tab === "bersama" ? (
        <SharedCodesPanel codes={data!.regcodes} teachers={data!.teachers} students={data!.students} onChanged={reload} />
      ) : tab === "peserta" ? (
        students.length === 0 ? <EmptyState title="Belum ada peserta" description="Tambahkan peserta satu per satu atau impor dari CSV. Setiap peserta otomatis mendapat kode akses." action={<Button onClick={() => setEditStudent("new")}>Tambah peserta</Button>} /> : (
          <Table>
            <thead><tr><Th>Nama</Th><Th>No. / Kelompok</Th><Th>Guru</Th><Th>Kode akses</Th><Th>Aktif</Th><Th>Terakhir masuk</Th><Th>Aksi</Th></tr></thead>
            <tbody>
              {students.map((s) => (
                <tr key={s.id} className="hover:bg-slate-50">
                  <Td>
                    <Link to={`/admin/pengguna/peserta/${s.id}`} className="font-semibold hover:text-royal">{s.profiles?.full_name}</Link>
                    <div className="mt-0.5 flex gap-1">
                      {s.is_netra && <Badge tone="blue">Netra</Badge>}
                      {s.is_kdkmp_knmp && <Badge tone="gold">KDKMP/KNMP · TPK {s.tpk_score ?? "–"}</Badge>}
                      {s.registration_code_id && <Badge tone="navy">Daftar sendiri</Badge>}
                    </div>
                  </Td>
                  <Td className="text-xs">{s.participant_number ?? "–"}<br /><span className="text-slate-500">{s.study_group ?? ""}</span></Td>
                  <Td className="text-sm">{teacherName(s.teacher_id)}</Td>
                  <Td>
                    {s.registration_code_id && sharedCode(s.registration_code_id) ? (
                      <div className="text-xs"><span className="font-mono font-bold tracking-wider">{sharedCode(s.registration_code_id)}</span><div className="text-slate-500">kode bersama</div></div>
                    ) : s.access_codes ? (
                      <button className="inline-flex items-center gap-1.5 rounded-lg bg-slate-100 px-2 py-1 font-mono text-sm font-bold tracking-wider hover:bg-slate-200"
                        onClick={() => { navigator.clipboard?.writeText(s.access_codes!.code); toast("Kode akses disalin"); }} title="Salin kode">
                        {s.access_codes.code} <Copy className="h-3.5 w-3.5 text-slate-500" />
                      </button>
                    ) : "–"}
                    {s.access_codes?.expires_at && <div className="mt-0.5 text-[11px] text-slate-500">s.d. {fmtDate(s.access_codes.expires_at)}</div>}
                  </Td>
                  <Td>
                    <Toggle checked={!!s.access_codes?.is_active} disabled={busy}
                      onChange={(v) => act(() => adminUsers({ action: "set_code_active", student_id: s.id, is_active: v }), v ? "Kode akses diaktifkan" : "Kode akses dinonaktifkan")} />
                  </Td>
                  <Td className="text-xs">{fmtDateTime(s.access_codes?.last_used_at)}</Td>
                  <Td>
                    <div className="flex gap-1">
                      <Button size="sm" variant="ghost" title="Ubah" onClick={() => setEditStudent(s)}><Pencil className="h-4 w-4" /></Button>
                      <Button size="sm" variant="ghost" title="Buat ulang kode akses" disabled={busy} onClick={() => act(async () => {
                        const r = await adminUsers<{ code: string }>({ action: "regenerate_code", student_id: s.id });
                        setNewCode({ name: s.profiles?.full_name ?? "", code: r.code });
                      }, "Kode akses baru dibuat")}><RefreshCcw className="h-4 w-4" /></Button>
                      <Button size="sm" variant="ghost" title="Hapus" className="text-red-600" onClick={() => setToDelete({ user_id: s.user_id, name: s.profiles?.full_name ?? "" })}><Trash2 className="h-4 w-4" /></Button>
                    </div>
                  </Td>
                </tr>
              ))}
            </tbody>
          </Table>
        )
      ) : (
        teachers.length === 0 ? <EmptyState title="Belum ada guru" action={<Button onClick={() => setEditTeacher("new")}>Tambah guru</Button>} /> : (
          <Table>
            <thead><tr><Th>Nama</Th><Th>Email</Th><Th>Instansi / Bidang</Th><Th>Peserta</Th><Th>Aksi</Th></tr></thead>
            <tbody>
              {teachers.map((t) => (
                <tr key={t.id} className="hover:bg-slate-50">
                  <Td className="font-semibold">{t.profiles?.full_name}</Td>
                  <Td className="text-sm">{t.profiles?.email}</Td>
                  <Td className="text-sm">{t.institution ?? "–"}<div className="text-xs text-slate-500">{t.specialty}</div></Td>
                  <Td>{data!.students.filter((s) => s.teacher_id === t.id).length}</Td>
                  <Td>
                    <div className="flex gap-1">
                      <Button size="sm" variant="ghost" onClick={() => setEditTeacher(t)}><Pencil className="h-4 w-4" /></Button>
                      <Button size="sm" variant="ghost" className="text-red-600" onClick={() => setToDelete({ user_id: t.user_id, name: t.profiles?.full_name ?? "" })}><Trash2 className="h-4 w-4" /></Button>
                    </div>
                  </Td>
                </tr>
              ))}
            </tbody>
          </Table>
        )
      )}

      {editStudent && <StudentForm student={editStudent === "new" ? null : editStudent} teachers={data?.teachers ?? []}
        onClose={() => setEditStudent(null)}
        onSaved={(code, name) => { setEditStudent(null); reload(); if (code) setNewCode({ name, code }); }} />}
      {editTeacher && <TeacherForm teacher={editTeacher === "new" ? null : editTeacher} onClose={() => setEditTeacher(null)} onSaved={() => { setEditTeacher(null); reload(); }} />}
      {bulkOpen && <BulkStudents teachers={data?.teachers ?? []} onClose={() => { setBulkOpen(false); reload(); }} />}

      <Modal open={!!newCode} onClose={() => setNewCode(null)} title="Kode akses peserta" size="sm"
        footer={<Button onClick={() => { navigator.clipboard?.writeText(newCode?.code ?? ""); toast("Disalin"); }} icon={<Copy className="h-4 w-4" />}>Salin kode</Button>}>
        <p className="text-sm text-slate-600">Berikan nama lengkap dan kode akses berikut kepada peserta untuk masuk:</p>
        <div className="mt-3 rounded-xl bg-navy p-4 text-center">
          <div className="text-sm text-white/70">{newCode?.name}</div>
          <div className="mt-1 font-mono text-3xl font-extrabold tracking-[0.2em] text-gold">{newCode?.code}</div>
        </div>
      </Modal>

      <ConfirmDialog open={!!toDelete} tone="danger" title="Hapus pengguna?" confirmLabel="Hapus permanen" loading={busy}
        message={<>Akun <strong>{toDelete?.name}</strong> beserta seluruh data terkait (termasuk riwayat ujian bila peserta) akan dihapus permanen.</>}
        onClose={() => setToDelete(null)}
        onConfirm={() => act(async () => { await adminUsers({ action: "delete_user", user_id: toDelete!.user_id }); setToDelete(null); }, "Pengguna dihapus")} />
    </div>
  );
}

function StudentForm({ student, teachers, onClose, onSaved }: {
  student: StudentRow | null; teachers: TeacherRow[]; onClose: () => void; onSaved: (code: string | null, name: string) => void;
}) {
  const toast = useToast();
  const [f, setF] = useState({
    full_name: student?.profiles?.full_name ?? "", phone: student?.profiles?.phone ?? "",
    participant_number: student?.participant_number ?? "", study_group: student?.study_group ?? "",
    teacher_id: student?.teacher_id ?? "", is_netra: student?.is_netra ?? false, is_kdkmp_knmp: student?.is_kdkmp_knmp ?? false,
    tpk_score: student?.tpk_score?.toString() ?? "", expires_at: student?.access_codes?.expires_at?.slice(0, 10) ?? "",
  });
  const [saving, setSaving] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const set = (k: keyof typeof f, v: string | boolean) => setF((s) => ({ ...s, [k]: v }));
  const nameErr = f.full_name.trim().length < 3 ? "Minimal 3 karakter" : null;
  const tpkErr = f.tpk_score && (Number.isNaN(Number(f.tpk_score)) || Number(f.tpk_score) < 0) ? "Nilai TPK tidak valid" : null;

  async function save() {
    if (nameErr || tpkErr) { setErr("Periksa kembali isian formulir."); return; }
    setSaving(true); setErr(null);
    const expires = f.expires_at ? new Date(f.expires_at + "T23:59:59").toISOString() : null;
    try {
      if (!student) {
        const r = await adminUsers<{ code: string; full_name: string }>({
          action: "create_student", ...f, teacher_id: f.teacher_id || null, tpk_score: f.tpk_score === "" ? null : Number(f.tpk_score), expires_at: expires,
        });
        toast("Peserta ditambahkan");
        onSaved(r.code, r.full_name);
      } else {
        unwrap(await supabase.from("profiles").update({ full_name: f.full_name.trim().replace(/\s+/g, " "), phone: f.phone || null }).eq("id", student.user_id));
        unwrap(await supabase.from("students").update({
          participant_number: f.participant_number || null, study_group: f.study_group || null, teacher_id: f.teacher_id || null,
          is_netra: f.is_netra, is_kdkmp_knmp: f.is_kdkmp_knmp, tpk_score: f.tpk_score === "" ? null : Number(f.tpk_score),
        }).eq("id", student.id));
        unwrap(await supabase.from("access_codes").update({ expires_at: expires }).eq("student_id", student.id));
        toast("Data peserta diperbarui");
        onSaved(null, f.full_name);
      }
    } catch (e) { setErr(errorMessage(e)); } finally { setSaving(false); }
  }

  return (
    <Modal open onClose={onClose} title={student ? "Ubah peserta" : "Tambah peserta"} size="lg"
      footer={<><Button variant="outline" onClick={onClose}>Batal</Button><Button onClick={save} loading={saving}>{student ? "Simpan" : "Simpan & buat kode akses"}</Button></>}>
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Nama lengkap" required error={nameErr} hint="Dipakai peserta untuk login bersama kode akses."><Input value={f.full_name} onChange={(e) => set("full_name", e.target.value)} /></Field>
        <Field label="No. peserta"><Input value={f.participant_number} onChange={(e) => set("participant_number", e.target.value)} /></Field>
        <Field label="Kelompok belajar"><Input value={f.study_group} onChange={(e) => set("study_group", e.target.value)} placeholder="Contoh: Kelas A" /></Field>
        <Field label="Guru / mentor">
          <Select value={f.teacher_id} onChange={(e) => set("teacher_id", e.target.value)}>
            <option value="">– Tanpa guru –</option>
            {teachers.map((t) => <option key={t.id} value={t.id}>{t.profiles?.full_name}</option>)}
          </Select>
        </Field>
        <Field label="No. HP"><Input value={f.phone} onChange={(e) => set("phone", e.target.value)} /></Field>
        <Field label="Kode akses berlaku sampai" hint="Kosongkan bila tanpa batas waktu."><Input type="date" value={f.expires_at} onChange={(e) => set("expires_at", e.target.value)} /></Field>
        <div className="space-y-3 sm:col-span-2">
          <Toggle checked={f.is_netra} onChange={(v) => set("is_netra", v)} label="Penyandang disabilitas sensorik netra (durasi 130 menit SKD / 120 menit SKB pada paket kebutuhan disabilitas)" />
          <Toggle checked={f.is_kdkmp_knmp} onChange={(v) => set("is_kdkmp_knmp", v)} label="Peserta seleksi SDM KDKMP / KNMP" />
        </div>
        {f.is_kdkmp_knmp && (
          <Field label="Nilai Tes Potensi Kognitif (TPK)" error={tpkErr} hint="Nilai ≥ 120 mendapat tambahan 10% nilai maksimal SKB pada paket yang mengaktifkan ketentuan ini.">
            <Input type="number" min={0} value={f.tpk_score} onChange={(e) => set("tpk_score", e.target.value)} />
          </Field>
        )}
      </div>
      {err && <Alert tone="error" className="mt-4">{err}</Alert>}
    </Modal>
  );
}

function TeacherForm({ teacher, onClose, onSaved }: { teacher: TeacherRow | null; onClose: () => void; onSaved: () => void }) {
  const toast = useToast();
  const [f, setF] = useState({
    full_name: teacher?.profiles?.full_name ?? "", email: teacher?.profiles?.email ?? "", phone: teacher?.profiles?.phone ?? "",
    institution: teacher?.institution ?? "", specialty: teacher?.specialty ?? "", password: "",
  });
  const [saving, setSaving] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const set = (k: keyof typeof f, v: string) => setF((s) => ({ ...s, [k]: v }));
  const errors = {
    full_name: f.full_name.trim().length < 3 ? "Minimal 3 karakter" : null,
    email: !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(f.email.trim()) ? "Format email tidak valid" : null,
    password: (!teacher && f.password.length < 8) || (teacher && f.password && f.password.length < 8) ? "Minimal 8 karakter" : null,
  };

  async function save() {
    if (Object.values(errors).some(Boolean)) { setErr("Periksa kembali isian formulir."); return; }
    setSaving(true); setErr(null);
    try {
      if (!teacher) {
        await adminUsers({ action: "create_teacher", ...f });
        toast("Guru ditambahkan");
      } else {
        unwrap(await supabase.from("profiles").update({ full_name: f.full_name.trim(), phone: f.phone || null }).eq("id", teacher.user_id));
        unwrap(await supabase.from("teachers").update({ institution: f.institution || null, specialty: f.specialty || null }).eq("id", teacher.id));
        const emailChanged = f.email.trim().toLowerCase() !== (teacher.profiles?.email ?? "");
        if (emailChanged || f.password) {
          await adminUsers({ action: "update_auth", user_id: teacher.user_id, email: emailChanged ? f.email : undefined, password: f.password || undefined });
        }
        toast("Data guru diperbarui");
      }
      onSaved();
    } catch (e) { setErr(errorMessage(e)); } finally { setSaving(false); }
  }

  return (
    <Modal open onClose={onClose} title={teacher ? "Ubah guru" : "Tambah guru"}
      footer={<><Button variant="outline" onClick={onClose}>Batal</Button><Button onClick={save} loading={saving}>Simpan</Button></>}>
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Nama lengkap" required error={errors.full_name}><Input value={f.full_name} onChange={(e) => set("full_name", e.target.value)} /></Field>
        <Field label="Email login" required error={errors.email}><Input type="email" value={f.email} onChange={(e) => set("email", e.target.value)} /></Field>
        <Field label={teacher ? "Kata sandi baru" : "Kata sandi"} required={!teacher} error={errors.password} hint={teacher ? "Kosongkan bila tidak diubah." : undefined}>
          <Input type="password" value={f.password} onChange={(e) => set("password", e.target.value)} autoComplete="new-password" />
        </Field>
        <Field label="No. HP"><Input value={f.phone} onChange={(e) => set("phone", e.target.value)} /></Field>
        <Field label="Instansi / lembaga"><Input value={f.institution} onChange={(e) => set("institution", e.target.value)} /></Field>
        <Field label="Bidang keahlian"><Input value={f.specialty} onChange={(e) => set("specialty", e.target.value)} placeholder="TWK, TIU, TKP, SKB Guru…" /></Field>
      </div>
      {err && <Alert tone="error" className="mt-4">{err}</Alert>}
    </Modal>
  );
}

interface BulkRow { nama: string; nomor_peserta?: string; kelompok?: string; email_guru?: string; netra?: string; kdkmp_knmp?: string; nilai_tpk?: string }

function BulkStudents({ teachers, onClose }: { teachers: TeacherRow[]; onClose: () => void }) {
  const [rows, setRows] = useState<BulkRow[]>([]);
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [results, setResults] = useState<{ row: number; ok: boolean; full_name: string; code?: string; error?: string }[] | null>(null);
  const yes = (v?: string) => /^(ya|y|1|true)$/i.test((v ?? "").trim());

  async function onFile(file: File) {
    setErr(null); setResults(null);
    try {
      const data = await parseCsvFile<BulkRow>(file);
      const bad = data.findIndex((r) => !r.nama || r.nama.trim().length < 3);
      if (bad >= 0) throw new Error(`Baris ${bad + 2}: kolom "nama" wajib diisi (min. 3 karakter).`);
      if (data.length > 500) throw new Error("Maksimal 500 peserta per impor.");
      setRows(data);
    } catch (e) { setErr(errorMessage(e)); setRows([]); }
  }

  async function submit() {
    setBusy(true); setErr(null);
    try {
      const payload = rows.map((r) => ({
        full_name: r.nama.trim(), participant_number: r.nomor_peserta || null, study_group: r.kelompok || null,
        teacher_id: teachers.find((t) => t.profiles?.email?.toLowerCase() === (r.email_guru ?? "").trim().toLowerCase())?.id ?? null,
        is_netra: yes(r.netra), is_kdkmp_knmp: yes(r.kdkmp_knmp), tpk_score: r.nilai_tpk ? Number(r.nilai_tpk) : null,
      }));
      const res = await adminUsers<{ results: { row: number; ok: boolean; full_name: string; code?: string; error?: string }[] }>({ action: "bulk_create_students", students: payload });
      setResults(res.results);
    } catch (e) { setErr(errorMessage(e)); } finally { setBusy(false); }
  }

  const template = () => downloadCsv("template-impor-peserta", [
    { nama: "Siti Rahmawati", nomor_peserta: "GA-0001", kelompok: "Kelas A", email_guru: "guru@contoh.id", netra: "tidak", kdkmp_knmp: "tidak", nilai_tpk: "" },
  ]);

  return (
    <Modal open onClose={onClose} title="Impor peserta dari CSV" size="lg"
      footer={results ? <>
        <Button variant="outline" onClick={() => downloadCsv(`hasil-impor-peserta-${today()}`, results.map((r) => ({ Baris: r.row, Nama: r.full_name, "Kode akses": r.code ?? "", Status: r.ok ? "Berhasil" : r.error })))}>Unduh kode akses</Button>
        <Button onClick={onClose}>Selesai</Button>
      </> : <><Button variant="outline" onClick={onClose}>Batal</Button><Button onClick={submit} loading={busy} disabled={!rows.length}>Impor {rows.length} peserta</Button></>}>
      {!results ? (
        <div className="space-y-4">
          <Alert tone="info">
            Kolom CSV: <code>nama</code> (wajib), <code>nomor_peserta</code>, <code>kelompok</code>, <code>email_guru</code>, <code>netra</code> (ya/tidak),
            <code> kdkmp_knmp</code> (ya/tidak), <code>nilai_tpk</code>. Pemisah koma atau titik koma.
            <button className="ml-2 font-semibold underline" onClick={template}>Unduh template</button>
          </Alert>
          <Input type="file" accept=".csv,text/csv" onChange={(e) => e.target.files?.[0] && onFile(e.target.files[0])} />
          {err && <Alert tone="error">{err}</Alert>}
          {rows.length > 0 && (
            <Table className="max-h-72 overflow-y-auto">
              <thead><tr><Th>#</Th><Th>Nama</Th><Th>No.</Th><Th>Kelompok</Th><Th>Guru</Th></tr></thead>
              <tbody>{rows.slice(0, 100).map((r, i) => (
                <tr key={i}><Td>{i + 1}</Td><Td>{r.nama}</Td><Td>{r.nomor_peserta}</Td><Td>{r.kelompok}</Td>
                  <Td className="text-xs">{r.email_guru ? (teachers.find((t) => t.profiles?.email?.toLowerCase() === r.email_guru!.trim().toLowerCase())?.profiles?.full_name ?? <span className="text-red-600">tidak ditemukan</span>) : "–"}</Td></tr>
              ))}</tbody>
            </Table>
          )}
        </div>
      ) : (
        <div className="space-y-3">
          <Alert tone="success">{results.filter((r) => r.ok).length} peserta berhasil dibuat, {results.filter((r) => !r.ok).length} gagal.</Alert>
          <Table className="max-h-80 overflow-y-auto">
            <thead><tr><Th>Baris</Th><Th>Nama</Th><Th>Kode akses</Th><Th>Status</Th></tr></thead>
            <tbody>{results.map((r) => (
              <tr key={r.row}><Td>{r.row}</Td><Td>{r.full_name}</Td><Td className="font-mono font-bold">{r.code ?? "–"}</Td>
                <Td>{r.ok ? <Badge tone="green">Berhasil</Badge> : <span className="text-xs text-red-600">{r.error}</span>}</Td></tr>
            ))}</tbody>
          </Table>
          <p className="flex items-center gap-1 text-xs text-slate-500"><KeyRound className="h-3.5 w-3.5" /> Simpan file kode akses sebelum menutup jendela ini.</p>
        </div>
      )}
    </Modal>
  );
}
