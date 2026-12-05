import { Copy, Pencil, Plus, Trash2, Users } from "lucide-react";
import { useState } from "react";
import { useToast } from "@/components/Toast";
import { Alert, Badge, Button, ConfirmDialog, EmptyState, Field, Input, Modal, Select, Table, Td, Th, Toggle } from "@/components/ui";
import { fmtDate } from "@/lib/format";
import { errorMessage, supabase } from "@/lib/supabase";
import { unwrap } from "@/lib/useAsync";

export interface SharedCode {
  id: string;
  code: string;
  label: string;
  teacher_id: string | null;
  study_group: string | null;
  is_active: boolean;
  expires_at: string | null;
  max_uses: number | null;
  used_count: number;
  created_at: string;
}
interface TeacherLite { id: string; profiles: { full_name: string } | null }
interface StudentLite { registration_code_id: string | null }

export function SharedCodesPanel({ codes, teachers, students, onChanged }: {
  codes: SharedCode[]; teachers: TeacherLite[]; students: StudentLite[]; onChanged: () => void;
}) {
  const toast = useToast();
  const [edit, setEdit] = useState<SharedCode | "new" | null>(null);
  const [del, setDel] = useState<SharedCode | null>(null);
  const [busy, setBusy] = useState(false);
  const teacherName = (id: string | null) => teachers.find((t) => t.id === id)?.profiles?.full_name ?? "–";
  const members = (id: string) => students.filter((s) => s.registration_code_id === id).length;
  const appUrl = window.location.origin;

  async function toggle(c: SharedCode, v: boolean) {
    setBusy(true);
    try { unwrap(await supabase.from("registration_codes").update({ is_active: v }).eq("id", c.id)); toast(v ? "Kode bersama diaktifkan" : "Kode bersama dinonaktifkan"); onChanged(); }
    catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
  }

  const shareText = (c: SharedCode) =>
    `Login simulasi CAT GO ASN 2026\nAlamat: ${appUrl}\nPilih tab "Peserta", isi nama lengkap Anda, dan kode akses: ${c.code}\nGunakan nama yang sama setiap kali masuk agar riwayat nilai Anda tersimpan.`;

  return (
    <div className="space-y-4">
      <Alert tone="info">
        <strong>Kode bersama</strong> dipakai banyak peserta sekaligus. Peserta cukup mengetik <strong>nama lengkap + kode bersama</strong> di tab Peserta;
        akunnya dibuat otomatis saat pertama kali masuk. Selanjutnya peserta masuk dengan nama yang sama.
        Nonaktifkan kodenya bila pendaftaran sudah ditutup. Peserta tertentu tetap bisa dinonaktifkan di tab Peserta.
      </Alert>
      <div className="flex justify-end">
        <Button icon={<Plus className="h-4 w-4" />} onClick={() => setEdit("new")}>Buat kode bersama</Button>
      </div>
      {codes.length === 0 ? (
        <EmptyState icon={<Users className="h-6 w-6" />} title="Belum ada kode bersama"
          description="Buat satu kode, misalnya GOASN2026, lalu bagikan ke semua peserta."
          action={<Button onClick={() => setEdit("new")}>Buat kode bersama</Button>} />
      ) : (
        <Table>
          <thead><tr><Th>Kode</Th><Th>Keterangan</Th><Th>Kelompok / Guru</Th><Th>Peserta terdaftar</Th><Th>Berlaku sampai</Th><Th>Aktif</Th><Th>Aksi</Th></tr></thead>
          <tbody>
            {codes.map((c) => (
              <tr key={c.id} className="hover:bg-slate-50">
                <Td>
                  <button className="inline-flex items-center gap-1.5 rounded-lg bg-navy px-2.5 py-1 font-mono text-sm font-bold tracking-wider text-gold"
                    onClick={() => { navigator.clipboard?.writeText(c.code); toast("Kode disalin"); }} title="Salin kode">
                    {c.code} <Copy className="h-3.5 w-3.5" />
                  </button>
                </Td>
                <Td className="text-sm">{c.label}</Td>
                <Td className="text-xs">{c.study_group ?? "–"}<div className="text-slate-500">{teacherName(c.teacher_id)}</div></Td>
                <Td>{members(c.id)}{c.max_uses ? <span className="text-xs text-slate-500"> / maks. {c.max_uses}</span> : ""}</Td>
                <Td className="text-xs">{c.expires_at ? fmtDate(c.expires_at) : "Tanpa batas"}</Td>
                <Td><Toggle checked={c.is_active} disabled={busy} onChange={(v) => toggle(c, v)} /></Td>
                <Td>
                  <div className="flex gap-1">
                    <Button size="sm" variant="ghost" title="Salin pesan untuk peserta"
                      onClick={() => { navigator.clipboard?.writeText(shareText(c)); toast("Pesan untuk peserta disalin. Tempel di WhatsApp."); }}>
                      Salin pesan
                    </Button>
                    <Button size="sm" variant="ghost" title="Ubah" onClick={() => setEdit(c)}><Pencil className="h-4 w-4" /></Button>
                    <Button size="sm" variant="ghost" title="Hapus" className="text-red-600" onClick={() => setDel(c)}><Trash2 className="h-4 w-4" /></Button>
                  </div>
                </Td>
              </tr>
            ))}
          </tbody>
        </Table>
      )}

      {edit && <SharedCodeForm code={edit === "new" ? null : edit} teachers={teachers}
        onClose={() => setEdit(null)} onSaved={() => { setEdit(null); onChanged(); }} />}
      <ConfirmDialog open={!!del} tone="danger" title="Hapus kode bersama?" confirmLabel="Hapus kode" loading={busy}
        message={<>Kode <strong>{del?.code}</strong> tidak bisa dipakai lagi untuk masuk. Akun peserta yang sudah terdaftar beserta nilainya <strong>tidak</strong> dihapus;
          agar mereka tetap bisa masuk, buat kode bersama baru atau berikan kode pribadi (tombol 🔄 di tab Peserta).</>}
        onClose={() => setDel(null)}
        onConfirm={async () => {
          setBusy(true);
          try { unwrap(await supabase.from("registration_codes").delete().eq("id", del!.id)); toast("Kode bersama dihapus"); setDel(null); onChanged(); }
          catch (e) { toast(errorMessage(e), "error"); } finally { setBusy(false); }
        }} />
    </div>
  );
}

function SharedCodeForm({ code, teachers, onClose, onSaved }: {
  code: SharedCode | null; teachers: TeacherLite[]; onClose: () => void; onSaved: () => void;
}) {
  const toast = useToast();
  const [f, setF] = useState({
    code: code?.code ?? "GOASN2026", label: code?.label ?? "Peserta GO ASN 2026", study_group: code?.study_group ?? "",
    teacher_id: code?.teacher_id ?? "", expires_at: code?.expires_at?.slice(0, 10) ?? "", max_uses: code?.max_uses?.toString() ?? "",
  });
  const [err, setErr] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const set = (k: keyof typeof f, v: string) => setF((s) => ({ ...s, [k]: v }));
  const codeErr = !/^[A-Z0-9]{6,20}$/.test(f.code) ? "6–20 huruf kapital/angka, tanpa spasi." : null;

  async function save() {
    if (codeErr) { setErr("Periksa kembali kode."); return; }
    if (f.max_uses && (!Number.isInteger(Number(f.max_uses)) || Number(f.max_uses) < 1)) { setErr("Batas peserta harus angka ≥ 1."); return; }
    setSaving(true); setErr(null);
    try {
      const clash = unwrap(await supabase.from("access_codes").select("id").eq("code", f.code).limit(1)) as unknown[];
      if (clash.length) throw new Error("Kode ini sudah dipakai sebagai kode pribadi seorang peserta. Pilih kode lain.");
      const row = {
        code: f.code, label: f.label.trim() || "Kode bersama", study_group: f.study_group.trim() || null, teacher_id: f.teacher_id || null,
        expires_at: f.expires_at ? new Date(f.expires_at + "T23:59:59").toISOString() : null, max_uses: f.max_uses ? Number(f.max_uses) : null,
      };
      unwrap(code ? await supabase.from("registration_codes").update(row).eq("id", code.id) : await supabase.from("registration_codes").insert(row));
      toast(code ? "Kode bersama diperbarui" : "Kode bersama dibuat");
      onSaved();
    } catch (e) {
      const m = errorMessage(e);
      setErr(/duplicate key/i.test(m) ? "Kode ini sudah ada. Pilih kode lain." : m);
    } finally { setSaving(false); }
  }

  return (
    <Modal open onClose={onClose} title={code ? "Ubah kode bersama" : "Buat kode bersama"}
      footer={<><Button variant="outline" onClick={onClose}>Batal</Button><Button onClick={save} loading={saving}>Simpan</Button></>}>
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Kode akses bersama" required error={codeErr} hint="Contoh: GOASN2026. Peserta mengetik kode ini.">
          <Input className="font-mono uppercase tracking-widest" value={f.code} maxLength={20}
            onChange={(e) => set("code", e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, ""))} />
        </Field>
        <Field label="Keterangan"><Input value={f.label} onChange={(e) => set("label", e.target.value)} /></Field>
        <Field label="Kelompok belajar" hint="Peserta yang mendaftar otomatis masuk kelompok ini.">
          <Input value={f.study_group} onChange={(e) => set("study_group", e.target.value)} placeholder="Contoh: Angkatan Desember" />
        </Field>
        <Field label="Guru / mentor" hint="Peserta yang mendaftar otomatis menjadi bimbingan guru ini.">
          <Select value={f.teacher_id} onChange={(e) => set("teacher_id", e.target.value)}>
            <option value="">– Tanpa guru –</option>
            {teachers.map((t) => <option key={t.id} value={t.id}>{t.profiles?.full_name}</option>)}
          </Select>
        </Field>
        <Field label="Berlaku sampai" hint="Kosongkan bila tanpa batas waktu."><Input type="date" value={f.expires_at} onChange={(e) => set("expires_at", e.target.value)} /></Field>
        <Field label="Batas jumlah peserta" hint="Kosongkan bila tidak dibatasi."><Input type="number" min={1} value={f.max_uses} onChange={(e) => set("max_uses", e.target.value)} /></Field>
      </div>
      <Alert tone="warning" className="mt-4">
        Siapa pun yang tahu kode ini dan nama seorang peserta bisa masuk sebagai peserta tersebut. Bagikan kode hanya kepada peserta Anda.
      </Alert>
      {err && <Alert tone="error" className="mt-3">{err}</Alert>}
      <p className="mt-3 flex items-center gap-1 text-xs text-slate-500"><Badge tone="slate">Tip</Badge> Setelah disimpan, klik "Salin pesan" untuk teks siap kirim ke WhatsApp.</p>
    </Modal>
  );
}
