// GO ASN 2026 – Edge Function manajemen akun (khusus super admin)
// Membuat/menghapus akun guru & peserta, kode akses, serta kata sandi.
// Deploy: supabase functions deploy admin-users
import { createClient, type SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const PARTICIPANT_DOMAIN = Deno.env.get("PARTICIPANT_EMAIL_DOMAIN") ?? "peserta.goasn.local";
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // tanpa O/0/I/1 agar tidak tertukar

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

class HttpError extends Error {
  constructor(public status: number, message: string) { super(message); }
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

function generateCode(length = 10): string {
  const bytes = crypto.getRandomValues(new Uint8Array(length));
  return Array.from(bytes, (b) => CODE_ALPHABET[b % CODE_ALPHABET.length]).join("");
}

function requireText(v: unknown, field: string, min = 1, max = 200): string {
  if (typeof v !== "string" || v.trim().length < min || v.trim().length > max) {
    throw new HttpError(400, `Kolom ${field} wajib diisi (${min}–${max} karakter).`);
  }
  return v.trim().replace(/\s+/g, " ");
}

function optText(v: unknown): string | null {
  return typeof v === "string" && v.trim() ? v.trim() : null;
}

interface StudentInput {
  full_name: string;
  teacher_id?: string | null;
  study_group?: string | null;
  participant_number?: string | null;
  phone?: string | null;
  is_netra?: boolean;
  is_kdkmp_knmp?: boolean;
  tpk_score?: number | null;
  expires_at?: string | null;
}

async function uniqueCode(admin: SupabaseClient): Promise<string> {
  for (let i = 0; i < 8; i++) {
    const code = generateCode();
    const { data } = await admin.from("access_codes").select("id").eq("code", code).maybeSingle();
    if (!data) return code;
  }
  throw new HttpError(500, "Gagal membuat kode akses unik, coba lagi.");
}

async function createStudent(admin: SupabaseClient, input: StudentInput, createdBy: string) {
  const fullName = requireText(input.full_name, "nama lengkap", 3, 120);
  const tpk = input.tpk_score === null || input.tpk_score === undefined || (input.tpk_score as unknown) === ""
    ? null : Number(input.tpk_score);
  if (tpk !== null && (Number.isNaN(tpk) || tpk < 0 || tpk > 1000)) throw new HttpError(400, "Nilai TPK tidak valid.");

  const code = await uniqueCode(admin);
  const email = `p-${crypto.randomUUID().replaceAll("-", "").slice(0, 16)}@${PARTICIPANT_DOMAIN}`;
  const { data: created, error } = await admin.auth.admin.createUser({
    email, password: code, email_confirm: true, user_metadata: { full_name: fullName, role: "peserta" },
  });
  if (error || !created.user) throw new HttpError(400, `Gagal membuat akun peserta: ${error?.message}`);
  const uid = created.user.id;

  try {
    await must(admin.from("profiles").insert({ id: uid, full_name: fullName, phone: optText(input.phone) }));
    await must(admin.from("user_roles").insert({ user_id: uid, role: "peserta" }));
    const { data: st, error: stErr } = await admin.from("students").insert({
      user_id: uid,
      teacher_id: input.teacher_id || null,
      study_group: optText(input.study_group),
      participant_number: optText(input.participant_number),
      is_netra: !!input.is_netra,
      is_kdkmp_knmp: !!input.is_kdkmp_knmp,
      tpk_score: tpk,
    }).select("id").single();
    if (stErr) throw new HttpError(400, stErr.message);
    await must(admin.from("access_codes").insert({
      code, student_id: st.id, created_by: createdBy, expires_at: input.expires_at || null,
    }));
    return { user_id: uid, student_id: st.id, full_name: fullName, code };
  } catch (e) {
    await admin.auth.admin.deleteUser(uid); // batalkan bila gagal di tengah jalan
    throw e;
  }
}

async function must(p: PromiseLike<{ error: { message: string } | null }>) {
  const { error } = await p;
  if (error) throw new HttpError(400, error.message);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Metode tidak didukung" }, 405);

  try {
    const authHeader = req.headers.get("Authorization") ?? "";
    const caller = createClient(SUPABASE_URL, ANON_KEY, { global: { headers: { Authorization: authHeader } } });
    const { data: userData } = await caller.auth.getUser();
    if (!userData.user) throw new HttpError(401, "Sesi tidak valid, silakan masuk kembali.");
    const { data: isAdmin, error: roleErr } = await caller.rpc("is_super_admin");
    if (roleErr || !isAdmin) throw new HttpError(403, "Hanya super admin yang dapat mengelola akun.");
    const callerId = userData.user.id;

    const admin = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false } });
    const body = await req.json().catch(() => ({}));
    const action = body?.action as string;

    switch (action) {
      case "create_teacher": {
        const fullName = requireText(body.full_name, "nama lengkap", 3, 120);
        const email = requireText(body.email, "email", 5, 200).toLowerCase();
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new HttpError(400, "Format email tidak valid.");
        const password = typeof body.password === "string" ? body.password : "";
        if (password.length < 8) throw new HttpError(400, "Kata sandi minimal 8 karakter.");
        const { data: created, error } = await admin.auth.admin.createUser({
          email, password, email_confirm: true, user_metadata: { full_name: fullName, role: "guru" },
        });
        if (error || !created.user) throw new HttpError(400, `Gagal membuat akun guru: ${error?.message}`);
        const uid = created.user.id;
        try {
          await must(admin.from("profiles").insert({ id: uid, full_name: fullName, email, phone: optText(body.phone) }));
          await must(admin.from("user_roles").insert({ user_id: uid, role: "guru" }));
          await must(admin.from("teachers").insert({
            user_id: uid, institution: optText(body.institution), specialty: optText(body.specialty),
          }));
        } catch (e) {
          await admin.auth.admin.deleteUser(uid);
          throw e;
        }
        return json({ user_id: uid });
      }

      case "create_student": {
        return json(await createStudent(admin, body as StudentInput, callerId));
      }

      case "bulk_create_students": {
        const rows = Array.isArray(body.students) ? body.students as StudentInput[] : [];
        if (rows.length === 0 || rows.length > 500) throw new HttpError(400, "Kirim 1–500 peserta per impor.");
        const results: Array<Record<string, unknown>> = [];
        for (const [i, row] of rows.entries()) {
          try {
            results.push({ row: i + 1, ok: true, ...(await createStudent(admin, row, callerId)) });
          } catch (e) {
            results.push({ row: i + 1, ok: false, full_name: row.full_name, error: (e as Error).message });
          }
        }
        return json({ results });
      }

      case "regenerate_code": {
        const studentId = requireText(body.student_id, "student_id");
        const { data: st, error } = await admin.from("students").select("id, user_id").eq("id", studentId).single();
        if (error || !st) throw new HttpError(404, "Peserta tidak ditemukan.");
        const code = await uniqueCode(admin);
        const { error: pwErr } = await admin.auth.admin.updateUserById(st.user_id, { password: code, ban_duration: "none" });
        if (pwErr) throw new HttpError(400, pwErr.message);
        await must(admin.from("access_codes").upsert(
          { student_id: st.id, code, is_active: true, created_by: callerId, created_at: new Date().toISOString() },
          { onConflict: "student_id" },
        ));
        return json({ code });
      }

      case "set_code_active": {
        const studentId = requireText(body.student_id, "student_id");
        const active = !!body.is_active;
        const { data: st, error } = await admin.from("students").select("id, user_id").eq("id", studentId).single();
        if (error || !st) throw new HttpError(404, "Peserta tidak ditemukan.");
        await must(admin.from("access_codes").update({
          is_active: active, expires_at: body.expires_at === undefined ? undefined : body.expires_at || null,
        }).eq("student_id", st.id));
        // blokir login & penyegaran token selama kode nonaktif
        const { error: banErr } = await admin.auth.admin.updateUserById(st.user_id, {
          ban_duration: active ? "none" : "876000h",
        });
        if (banErr) throw new HttpError(400, banErr.message);
        return json({ ok: true });
      }

      case "update_auth": {
        const userId = requireText(body.user_id, "user_id");
        const patch: { email?: string; password?: string } = {};
        if (optText(body.email)) patch.email = String(body.email).trim().toLowerCase();
        if (optText(body.password)) {
          if (String(body.password).length < 8) throw new HttpError(400, "Kata sandi minimal 8 karakter.");
          patch.password = String(body.password);
        }
        if (!patch.email && !patch.password) throw new HttpError(400, "Tidak ada perubahan.");
        const { error } = await admin.auth.admin.updateUserById(userId, { ...patch, email_confirm: true } as never);
        if (error) throw new HttpError(400, error.message);
        if (patch.email) await must(admin.from("profiles").update({ email: patch.email }).eq("id", userId));
        return json({ ok: true });
      }

      case "delete_user": {
        const userId = requireText(body.user_id, "user_id");
        if (userId === callerId) throw new HttpError(400, "Anda tidak dapat menghapus akun sendiri.");
        const { error } = await admin.auth.admin.deleteUser(userId);
        if (error) throw new HttpError(400, error.message);
        return json({ ok: true });
      }

      default:
        throw new HttpError(400, `Aksi tidak dikenal: ${action}`);
    }
  } catch (e) {
    const status = e instanceof HttpError ? e.status : 500;
    return json({ error: (e as Error).message ?? "Terjadi kesalahan" }, status);
  }
});
