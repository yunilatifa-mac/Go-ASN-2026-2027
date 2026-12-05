import { createClient } from "@supabase/supabase-js";

// Alamat proyek dan kunci publik (publishable/anon) Supabase GO ASN.
// Keduanya memang dirancang untuk dipasang di website; data tetap dijaga RLS.
// Variabel lingkungan VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY (bila diisi dengan benar) akan dipakai lebih dulu.
const DEFAULT_URL = "https://qhhtvpzkrdjqgmqlebmh.supabase.co";
const DEFAULT_PUBLIC_KEY = "sb_publishable_YI3ukaxZG_FXikhTljTzVg_FqRZNUjV";

function cleanUrl(v: string | undefined): string | undefined {
  const t = v?.trim().replace(/\/rest\/v1\/?$/, "").replace(/\/+$/, "");
  return t && /^https?:\/\/[^\s]+$/.test(t) ? t : undefined;
}
function cleanKey(v: string | undefined): string | undefined {
  const t = v?.trim();
  return t && t.length > 20 && !/\s/.test(t) ? t : undefined;
}

const url = cleanUrl(import.meta.env.VITE_SUPABASE_URL as string | undefined) ?? DEFAULT_URL;
const anonKey = cleanKey(import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined) ?? DEFAULT_PUBLIC_KEY;

export const isConfigured = Boolean(url && anonKey);

export const supabase = createClient(url, anonKey, {
  auth: { persistSession: true, autoRefreshToken: true, storageKey: "goasn-auth" },
});

/** Pesan galat yang ramah untuk pengguna. */
export function errorMessage(e: unknown): string {
  if (!e) return "Terjadi kesalahan.";
  if (typeof e === "string") return e;
  const anyE = e as { message?: string; error_description?: string; details?: string };
  const msg = anyE.message || anyE.error_description || anyE.details || "Terjadi kesalahan.";
  if (/Failed to fetch|NetworkError|network/i.test(msg)) return "Koneksi terputus. Periksa jaringan Anda lalu coba lagi.";
  if (/JWT expired|invalid JWT/i.test(msg)) return "Sesi Anda berakhir. Silakan masuk kembali.";
  if (/row-level security|permission denied|42501/i.test(msg)) return "Anda tidak memiliki akses untuk tindakan ini.";
  return msg;
}

/** Memanggil RPC dan melempar galat bila gagal. */
export async function rpc<T>(fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn, args ?? {});
  if (error) throw error;
  return data as T;
}

/** Memanggil edge function admin-users. */
export async function adminUsers<T = Record<string, unknown>>(body: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.functions.invoke("admin-users", { body });
  if (error) {
    // ambil pesan dari badan respons bila ada
    const ctx = (error as { context?: Response }).context;
    if (ctx && typeof ctx.json === "function") {
      try {
        const j = await ctx.json();
        if (j?.error) throw new Error(j.error);
      } catch (inner) {
        if (inner instanceof Error && inner.message) throw inner;
      }
    }
    throw error;
  }
  if (data?.error) throw new Error(data.error);
  return data as T;
}
