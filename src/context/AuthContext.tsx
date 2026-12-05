import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import type { Session } from "@supabase/supabase-js";
import { errorMessage, rpc, supabase } from "@/lib/supabase";
import type { Account } from "@/lib/types";

interface AuthState {
  session: Session | null;
  account: Account | null;
  loading: boolean;
  error: string | null;
  signInStaff: (email: string, password: string) => Promise<void>;
  signInParticipant: (fullName: string, code: string) => Promise<void>;
  signOut: () => Promise<void>;
  refreshAccount: () => Promise<void>;
}

const AuthContext = createContext<AuthState | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [account, setAccount] = useState<Account | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadAccount = useCallback(async (s: Session | null) => {
    if (!s) {
      setAccount(null);
      return;
    }
    try {
      const acc = await rpc<Account>("get_my_account");
      setAccount(acc);
      setError(null);
    } catch (e) {
      setAccount(null);
      setError(errorMessage(e));
    }
  }, []);

  useEffect(() => {
    let mounted = true;
    supabase.auth.getSession().then(async ({ data }) => {
      if (!mounted) return;
      setSession(data.session);
      await loadAccount(data.session);
      setLoading(false);
    });
    const { data: sub } = supabase.auth.onAuthStateChange((event, s) => {
      setSession(s);
      if (event === "SIGNED_IN" || event === "SIGNED_OUT" || event === "USER_UPDATED") {
        // hindari panggilan supabase di dalam callback secara sinkron
        setTimeout(() => loadAccount(s), 0);
      }
    });
    return () => {
      mounted = false;
      sub.subscription.unsubscribe();
    };
  }, [loadAccount]);

  const signInStaff = useCallback(async (email: string, password: string) => {
    const { data, error: err } = await supabase.auth.signInWithPassword({ email: email.trim().toLowerCase(), password });
    if (err) throw new Error(/invalid/i.test(err.message) ? "Email atau kata sandi salah." : err.message);
    const acc = await rpc<Account>("get_my_account");
    if (!acc.role || acc.role === "peserta") {
      await supabase.auth.signOut();
      throw new Error("Akun ini bukan akun admin atau guru. Peserta masuk melalui tab Peserta.");
    }
    setSession(data.session);
    setAccount(acc);
  }, []);

  const signInParticipant = useCallback(async (fullName: string, code: string) => {
    const cleanCode = code.trim().toUpperCase();
    // 1) kode akses pribadi (dibuat admin per peserta)
    const email = await rpc<string | null>("participant_login_email", { p_full_name: fullName, p_code: cleanCode });
    if (email) {
      const { data, error: err } = await supabase.auth.signInWithPassword({ email, password: cleanCode });
      if (err) throw new Error(/banned/i.test(err.message) ? "Kode akses Anda sedang dinonaktifkan. Hubungi admin." : "Gagal masuk. Hubungi admin untuk memeriksa kode akses Anda.");
      const acc = await rpc<Account>("get_my_account");
      setSession(data.session);
      setAccount(acc);
      return;
    }
    // 2) kode bersama: akun dibuat otomatis bila nama belum terdaftar
    const { data: fn, error: fnErr } = await supabase.functions.invoke("participant-login", {
      body: { full_name: fullName, code: cleanCode },
    });
    if (fnErr || !fn?.access_token) {
      let msg = fn?.error as string | undefined;
      const ctx = (fnErr as { context?: Response } | null)?.context;
      if (!msg && ctx && typeof ctx.json === "function") {
        try { msg = (await ctx.json())?.error; } catch { /* abaikan */ }
      }
      throw new Error(msg || "Nama lengkap atau kode akses tidak sesuai, atau kode akses sudah tidak aktif.");
    }
    const { data: s2, error: sErr } = await supabase.auth.setSession({ access_token: fn.access_token, refresh_token: fn.refresh_token });
    if (sErr) throw new Error("Gagal masuk. Coba lagi.");
    const acc = await rpc<Account>("get_my_account");
    setSession(s2.session);
    setAccount(acc);
  }, []);

  const signOut = useCallback(async () => {
    await supabase.auth.signOut();
    setSession(null);
    setAccount(null);
  }, []);

  const refreshAccount = useCallback(() => loadAccount(session), [loadAccount, session]);

  const value = useMemo(
    () => ({ session, account, loading, error, signInStaff, signInParticipant, signOut, refreshAccount }),
    [session, account, loading, error, signInStaff, signInParticipant, signOut, refreshAccount],
  );
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth harus dipakai di dalam AuthProvider");
  return ctx;
}

export function homePath(role: Account["role"]) {
  if (role === "super_admin") return "/admin";
  if (role === "guru") return "/guru";
  if (role === "peserta") return "/peserta";
  return "/masuk";
}
