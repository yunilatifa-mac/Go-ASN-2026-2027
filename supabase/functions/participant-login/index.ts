// GO ASN 2026 – Edge Function login peserta dengan KODE BERSAMA.
// Peserta mengetik nama lengkap + kode bersama. Bila nama itu belum terdaftar
// pada kode tersebut, akun peserta dibuat otomatis. Fungsi mengembalikan sesi login.
// Deploy dengan "Verify JWT" NONAKTIF (dipanggil sebelum peserta login).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const PARTICIPANT_DOMAIN = Deno.env.get("PARTICIPANT_EMAIL_DOMAIN") ?? "peserta.goasn.local";
const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const GENERIC = "Nama lengkap atau kode akses tidak sesuai, atau kode tidak aktif.";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

function randomString(length: number, alphabet = CODE_ALPHABET) {
  const bytes = crypto.getRandomValues(new Uint8Array(length));
  return Array.from(bytes, (b) => alphabet[b % alphabet.length]).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Metode tidak didukung" }, 405);

  try {
    const body = await req.json().catch(() => ({}));
    const fullName = typeof body.full_name === "string" ? body.full_name.trim().replace(/\s+/g, " ") : "";
    const code = typeof body.code === "string" ? body.code.trim().toUpperCase() : "";
    if (fullName.length < 3 || fullName.length > 120) return json({ error: "Nama lengkap minimal 3 karakter." }, 400);
    if (!/^[A-Z0-9]{6,20}$/.test(code)) return json({ error: GENERIC }, 401);

    const admin = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false } });

    const { data: rc } = await admin.rpc("shared_code_lookup", { p_code: code });
    if (!rc?.id) return json({ error: GENERIC }, 401);

    const { data: found } = await admin.rpc("shared_code_find_student", { p_code_id: rc.id, p_full_name: fullName });
    let userId: string;
    let email: string;
    let created = false;

    if (Array.isArray(found) && found.length > 0) {
      if (!found[0].personal_code_active) {
        return json({ error: "Akun Anda sedang dinonaktifkan admin. Hubungi admin." }, 403);
      }
      userId = found[0].user_id;
      email = found[0].email;
    } else {
      const { data: claimed } = await admin.rpc("shared_code_claim", { p_code_id: rc.id });
      if (!claimed) return json({ error: "Kuota peserta untuk kode ini sudah penuh. Hubungi admin." }, 403);

      email = `p-${crypto.randomUUID().replaceAll("-", "").slice(0, 16)}@${PARTICIPANT_DOMAIN}`;
      const { data: cu, error: cuErr } = await admin.auth.admin.createUser({
        email, password: randomString(32), email_confirm: true,
        user_metadata: { full_name: fullName, role: "peserta", via: "kode_bersama" },
      });
      if (cuErr || !cu.user) return json({ error: `Gagal membuat akun: ${cuErr?.message}` }, 500);
      userId = cu.user.id;
      created = true;
      try {
        const steps = [
          () => admin.from("profiles").insert({ id: userId, full_name: fullName }),
          () => admin.from("user_roles").insert({ user_id: userId, role: "peserta" }),
        ];
        for (const s of steps) { const { error } = await s(); if (error) throw error; }
        const { data: st, error: stErr } = await admin.from("students").insert({
          user_id: userId, teacher_id: rc.teacher_id, study_group: rc.study_group, registration_code_id: rc.id,
        }).select("id").single();
        if (stErr) throw stErr;
        // kode pribadi cadangan: admin bisa menonaktifkan peserta ini secara terpisah
        let personal = randomString(10);
        for (let i = 0; i < 5; i++) {
          const { data: dup } = await admin.from("access_codes").select("id").eq("code", personal).maybeSingle();
          if (!dup) break;
          personal = randomString(10);
        }
        const { error: acErr } = await admin.from("access_codes").insert({ code: personal, student_id: st.id });
        if (acErr) throw acErr;
      } catch (e) {
        await admin.auth.admin.deleteUser(userId);
        return json({ error: `Gagal menyiapkan akun: ${(e as Error).message}` }, 500);
      }
    }

    // kata sandi sekali pakai untuk membuat sesi login
    const oneTime = randomString(32);
    const { error: pwErr } = await admin.auth.admin.updateUserById(userId, { password: oneTime });
    if (pwErr) return json({ error: pwErr.message }, 500);
    const anon = createClient(SUPABASE_URL, ANON_KEY, { auth: { persistSession: false } });
    const { data: sess, error: siErr } = await anon.auth.signInWithPassword({ email, password: oneTime });
    if (siErr || !sess.session) return json({ error: `Gagal masuk: ${siErr?.message}` }, 500);

    return json({ access_token: sess.session.access_token, refresh_token: sess.session.refresh_token, created });
  } catch (e) {
    return json({ error: (e as Error).message ?? "Terjadi kesalahan" }, 500);
  }
});
