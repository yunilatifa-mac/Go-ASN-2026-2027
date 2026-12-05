import { BadgeCheck, BookOpenCheck, Library, Sparkles, Trophy, KeyRound, ShieldCheck, Timer, UserRound } from "lucide-react";
import { useState, type FormEvent } from "react";
import { Navigate, useNavigate } from "react-router-dom";
import { Logo } from "@/components/AppLayout";
import { BrandWordmark } from "@/components/Brand";
import { Alert, Button, Field, Input, Tabs } from "@/components/ui";
import { homePath, useAuth } from "@/context/AuthContext";

type Mode = "peserta" | "staf";

export default function Login() {
  const { session, account, loading, signInParticipant, signInStaff } = useAuth();
  const navigate = useNavigate();
  const [mode, setMode] = useState<Mode>("peserta");
  const [name, setName] = useState("");
  const [code, setCode] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [touched, setTouched] = useState(false);

  if (!loading && session && account?.role) return <Navigate to={homePath(account.role)} replace />;

  const nameErr = touched && name.trim().length < 3 ? "Nama lengkap minimal 3 karakter." : null;
  const codeErr = touched && !/^[A-Za-z0-9]{6,20}$/.test(code.trim()) ? "Kode akses 6–20 huruf/angka." : null;
  const emailErr = touched && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim()) ? "Format email tidak valid." : null;
  const pwErr = touched && password.length < 8 ? "Kata sandi minimal 8 karakter." : null;

  async function submit(e: FormEvent) {
    e.preventDefault();
    setTouched(true);
    setError(null);
    if (mode === "peserta" ? (name.trim().length < 3 || !/^[A-Za-z0-9]{6,20}$/.test(code.trim()))
      : (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim()) || password.length < 8)) return;
    setBusy(true);
    try {
      if (mode === "peserta") {
        await signInParticipant(name, code);
        navigate("/peserta", { replace: true });
      } else {
        await signInStaff(email, password);
        navigate("/", { replace: true });
      }
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="grid min-h-screen lg:grid-cols-2">
      <section className="relative hidden overflow-hidden bg-gradient-to-br from-navy via-[#13306b] to-royal p-12 text-white lg:flex lg:flex-col lg:justify-between">
        <div className="pointer-events-none absolute inset-0 opacity-[0.07] [background-image:linear-gradient(white_1px,transparent_1px),linear-gradient(90deg,white_1px,transparent_1px)] [background-size:40px_40px]" />
        <div className="pointer-events-none absolute -right-24 -top-24 h-96 w-96 rounded-full bg-gold/25 blur-3xl" />
        <div className="pointer-events-none absolute -bottom-40 -left-24 h-[28rem] w-[28rem] rounded-full bg-royal/40 blur-3xl" />
        <Logo light />
        <div className="relative">
          <BrandWordmark light size="lg" className="mb-3 block" />
          <div />
          <span className="inline-flex items-center gap-2 rounded-full border border-gold/40 bg-gold/10 px-3 py-1 text-xs font-semibold uppercase tracking-wider text-gold">
            <Sparkles className="h-3.5 w-3.5" /> Kisi-kisi terbaru · KepmenPANRB 674/2026
          </span>
          <h1 className="mt-4 text-[2.6rem] font-extrabold leading-[1.1] tracking-tight">
            Persiapkan Dirimu,<br /><span className="bg-gradient-to-r from-gold to-amber-200 bg-clip-text text-transparent">Raih Karier ASN Impianmu!</span>
          </h1>
          <p className="mt-4 max-w-md text-white/75">
            Simulasi CAT SKD dan SKB dengan jumlah soal, durasi, pembobotan, dan nilai ambang batas yang sama seperti ujian sesungguhnya.
          </p>

          <div className="mt-7 grid max-w-lg grid-cols-3 gap-3">
            {[
              { n: "1.100", l: "soal SKD" },
              { n: "10", l: "paket simulasi" },
              { n: "100", l: "menit per paket" },
            ].map((x) => (
              <div key={x.l} className="rounded-2xl border border-white/15 bg-white/10 px-4 py-3 backdrop-blur-sm">
                <div className="text-3xl font-extrabold text-gold">{x.n}</div>
                <div className="text-xs font-medium text-white/80">{x.l}</div>
              </div>
            ))}
          </div>

          <div className="mt-4 flex max-w-lg items-center gap-3 rounded-2xl bg-gold px-4 py-3 text-navy shadow-lg shadow-black/20">
            <span className="grid h-10 w-10 shrink-0 place-items-center rounded-xl bg-navy text-gold"><BookOpenCheck className="h-5 w-5" /></span>
            <div>
              <div className="font-bold">Disertai pembahasan &amp; analisis kemampuan</div>
              <div className="text-xs font-medium text-navy/75">Lihat kunci, penjelasan, dan kekuatan–kelemahan per materi setelah selesai.</div>
            </div>
          </div>

          <ul className="mt-5 grid max-w-lg grid-cols-2 gap-x-4 gap-y-3 text-sm text-white/85">
            <li className="flex items-center gap-2"><Timer className="h-4 w-4 shrink-0 text-gold" /> Nilai maksimal 550</li>
            <li className="flex items-center gap-2"><ShieldCheck className="h-4 w-4 shrink-0 text-gold" /> Kunci jawaban aman di server</li>
            <li className="flex items-center gap-2"><BadgeCheck className="h-4 w-4 shrink-0 text-gold" /> Ambang batas umum &amp; khusus</li>
            <li className="flex items-center gap-2"><Trophy className="h-4 w-4 shrink-0 text-gold" /> Ranking antarpeserta</li>
          </ul>
        </div>
        <p className="relative mt-6 text-xs text-white/50">© 2026 BUNIEDU · GO ASN 2026 · Platform simulasi sesuai kisi-kisi terbaru 2026.</p>
      </section>

      <section className="flex items-center justify-center px-5 py-10">
        <div className="w-full max-w-md">
          <div className="mb-6 lg:hidden">
            <div className="flex items-center justify-between gap-3">
              <Logo />
              <BrandWordmark size="sm" />
            </div>
          </div>
          <h2 className="text-2xl font-bold text-navy">Masuk ke GO ASN 2026</h2>
          <p className="mt-1 text-sm text-slate-500">Pilih jenis akun Anda.</p>
          <div className="mt-3 flex flex-wrap gap-2 lg:hidden">
            <p className="inline-flex items-center gap-2 rounded-full bg-gold px-3 py-1 text-xs font-bold text-navy">
              <Library className="h-4 w-4" /> 1.100 soal SKD sesuai kisi-kisi terbaru
            </p>
            <p className="inline-flex items-center gap-2 rounded-full bg-gold/15 px-3 py-1 text-xs font-semibold text-navy">
              <BookOpenCheck className="h-4 w-4 text-gold" /> Disertai pembahasan & analisis kemampuan
            </p>
          </div>

          <div className="mt-6">
            <Tabs<Mode> value={mode} onChange={(m) => { setMode(m); setError(null); setTouched(false); }}
              items={[{ value: "peserta", label: "Peserta" }, { value: "staf", label: "Admin / Guru" }]} />
          </div>

          <form onSubmit={submit} className="mt-6 space-y-4" noValidate>
            {mode === "peserta" ? (
              <>
                <Field label="Nama lengkap" required error={nameErr} hint="Tulis sesuai nama yang didaftarkan admin.">
                  <div className="relative">
                    <UserRound className="pointer-events-none absolute left-3 top-3 h-4 w-4 text-slate-400" />
                    <Input className="pl-9" value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" placeholder="Contoh: Siti Rahmawati" />
                  </div>
                </Field>
                <Field label="Kode akses" required error={codeErr}>
                  <div className="relative">
                    <KeyRound className="pointer-events-none absolute left-3 top-3 h-4 w-4 text-slate-400" />
                    <Input className="pl-9 font-mono uppercase tracking-widest" value={code} maxLength={20}
                      onChange={(e) => setCode(e.target.value.toUpperCase())} autoComplete="one-time-code" placeholder="XXXXXXXXXX" />
                  </div>
                </Field>
              </>
            ) : (
              <>
                <Field label="Email" required error={emailErr}>
                  <Input type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" placeholder="nama@instansi.go.id" />
                </Field>
                <Field label="Kata sandi" required error={pwErr}>
                  <Input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" />
                </Field>
              </>
            )}
            {error && <Alert tone="error">{error}</Alert>}
            <Button type="submit" size="lg" className="w-full" loading={busy}>Masuk</Button>
          </form>
          <p className="mt-6 text-center text-xs text-slate-500">
            {mode === "peserta"
              ? "Belum punya kode akses? Hubungi admin atau guru pembimbing Anda."
              : "Akun admin dan guru dibuat oleh super admin."}
          </p>
        </div>
      </section>
    </div>
  );
}
