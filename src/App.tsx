import { lazy, Suspense, type ReactNode } from "react";
import { BrowserRouter, Navigate, Route, Routes, useLocation } from "react-router-dom";
import AppLayout from "@/components/AppLayout";
import { Alert, Button, Loading } from "@/components/ui";
import { homePath, useAuth } from "@/context/AuthContext";
import { isConfigured } from "@/lib/supabase";
import type { AppRole } from "@/lib/types";
import Login from "@/pages/Login";

const PesertaDashboard = lazy(() => import("@/pages/peserta/Dashboard"));
const PesertaPackages = lazy(() => import("@/pages/peserta/Packages"));
const PesertaHistory = lazy(() => import("@/pages/peserta/History"));
const TargetSkb = lazy(() => import("@/pages/peserta/TargetSkb"));
const Exam = lazy(() => import("@/pages/peserta/Exam"));
const RankingPage = lazy(() => import("@/pages/shared/RankingPage"));
const ResultPage = lazy(() => import("@/pages/shared/ResultPage"));
const GuruDashboard = lazy(() => import("@/pages/guru/Dashboard"));
const GuruStudents = lazy(() => import("@/pages/guru/Students"));
const StudentDetail = lazy(() => import("@/pages/shared/StudentDetail"));
const AdminDashboard = lazy(() => import("@/pages/admin/Dashboard"));
const AdminUsers = lazy(() => import("@/pages/admin/Users"));
const AdminPackages = lazy(() => import("@/pages/admin/Packages"));
const PackageEditor = lazy(() => import("@/pages/admin/PackageEditor"));
const QuestionBankPage = lazy(() => import("@/pages/admin/QuestionBank"));
const QuestionEditor = lazy(() => import("@/pages/admin/QuestionEditor"));
const ImportPage = lazy(() => import("@/pages/admin/Import"));
const AdminResults = lazy(() => import("@/pages/admin/Results"));
const SettingsPage = lazy(() => import("@/pages/admin/Settings"));

function RequireRole({ roles, children }: { roles: AppRole[]; children: ReactNode }) {
  const { session, account, loading, error, signOut } = useAuth();
  const location = useLocation();
  if (loading) return <div className="min-h-screen"><Loading label="Memeriksa sesi…" /></div>;
  if (!session) return <Navigate to="/masuk" replace state={{ from: location.pathname }} />;
  if (!account) {
    return (
      <div className="mx-auto max-w-md p-8">
        <Alert tone="error">{error ?? "Data akun tidak dapat dimuat."}</Alert>
        <Button className="mt-4" variant="outline" onClick={signOut}>Keluar</Button>
      </div>
    );
  }
  if (!account.role) {
    return (
      <div className="mx-auto max-w-md p-8">
        <Alert tone="warning">
          {account.raw_role === "peserta"
            ? "Kode akses Anda sedang nonaktif atau sudah kedaluwarsa. Hubungi admin untuk mengaktifkannya kembali."
            : "Akun Anda belum memiliki peran. Hubungi super admin."}
        </Alert>
        <Button className="mt-4" variant="outline" onClick={signOut}>Keluar</Button>
      </div>
    );
  }
  if (!roles.includes(account.role)) return <Navigate to={homePath(account.role)} replace />;
  return <>{children}</>;
}

function HomeRedirect() {
  const { session, account, loading } = useAuth();
  if (loading) return <div className="min-h-screen"><Loading label="Memeriksa sesi…" /></div>;
  if (!session || !account?.role) return <Navigate to="/masuk" replace />;
  return <Navigate to={homePath(account.role)} replace />;
}

function NotConfigured() {
  return (
    <div className="mx-auto max-w-xl p-8">
      <Alert tone="warning">
        Aplikasi belum terhubung ke Supabase. Salin <code>.env.example</code> menjadi <code>.env</code>, isi
        <code> VITE_SUPABASE_URL</code> dan <code>VITE_SUPABASE_ANON_KEY</code>, lalu jalankan ulang. Panduan lengkap ada di README.
      </Alert>
    </div>
  );
}

function NotFound() {
  return (
    <div className="mx-auto max-w-md p-10 text-center">
      <h1 className="text-3xl font-bold text-navy">Halaman tidak ditemukan</h1>
      <p className="mt-2 text-slate-500">Alamat yang Anda buka tidak tersedia.</p>
      <a href="/" className="mt-6 inline-block font-semibold text-royal">Kembali ke beranda</a>
    </div>
  );
}

export default function App() {
  if (!isConfigured) return <NotConfigured />;
  const page = (node: ReactNode) => <Suspense fallback={<Loading />}>{node}</Suspense>;
  return (
    <BrowserRouter>
      <Routes>
        <Route path="/" element={<HomeRedirect />} />
        <Route path="/masuk" element={<Login />} />

        {/* Halaman ujian tampil penuh tanpa sidebar agar fokus */}
        <Route path="/ujian/:sessionId" element={<RequireRole roles={["peserta"]}>{page(<Exam />)}</RequireRole>} />

        <Route element={<RequireRole roles={["peserta"]}><AppLayout /></RequireRole>}>
          <Route path="/peserta" element={page(<PesertaDashboard />)} />
          <Route path="/peserta/target" element={page(<TargetSkb />)} />
          <Route path="/peserta/paket" element={page(<PesertaPackages />)} />
          <Route path="/peserta/riwayat" element={page(<PesertaHistory />)} />
          <Route path="/peserta/ranking" element={page(<RankingPage />)} />
          <Route path="/peserta/hasil/:resultId" element={page(<ResultPage />)} />
        </Route>

        <Route element={<RequireRole roles={["guru"]}><AppLayout /></RequireRole>}>
          <Route path="/guru" element={page(<GuruDashboard />)} />
          <Route path="/guru/peserta" element={page(<GuruStudents />)} />
          <Route path="/guru/peserta/:studentId" element={page(<StudentDetail />)} />
          <Route path="/guru/ranking" element={page(<RankingPage />)} />
          <Route path="/guru/hasil/:resultId" element={page(<ResultPage />)} />
        </Route>

        <Route element={<RequireRole roles={["super_admin"]}><AppLayout /></RequireRole>}>
          <Route path="/admin" element={page(<AdminDashboard />)} />
          <Route path="/admin/pengguna" element={page(<AdminUsers />)} />
          <Route path="/admin/pengguna/peserta/:studentId" element={page(<StudentDetail />)} />
          <Route path="/admin/paket" element={page(<AdminPackages />)} />
          <Route path="/admin/paket/:packageId" element={page(<PackageEditor />)} />
          <Route path="/admin/bank-soal" element={page(<QuestionBankPage />)} />
          <Route path="/admin/soal/baru" element={page(<QuestionEditor />)} />
          <Route path="/admin/soal/:questionId" element={page(<QuestionEditor />)} />
          <Route path="/admin/impor" element={page(<ImportPage />)} />
          <Route path="/admin/hasil" element={page(<AdminResults />)} />
          <Route path="/admin/hasil/:resultId" element={page(<ResultPage />)} />
          <Route path="/admin/ranking" element={page(<RankingPage />)} />
          <Route path="/admin/pengaturan" element={page(<SettingsPage />)} />
        </Route>

        <Route path="*" element={<NotFound />} />
      </Routes>
    </BrowserRouter>
  );
}
