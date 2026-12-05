import { createClient } from "@supabase/supabase-js";

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;

export const isConfigured = Boolean(url && anonKey);

export const supabase = createClient(url ?? "http://localhost:54321", anonKey ?? "public-anon-key", {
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
