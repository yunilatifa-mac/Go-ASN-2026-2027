import clsx from "clsx";
import {
  BarChart3, BookOpenCheck, ClipboardList, FileSpreadsheet, GraduationCap, History, LayoutDashboard, LogOut,
  Menu, Package, Settings, Trophy, Upload, Users, X, Crosshair } from "lucide-react";
import { useState, type ReactNode } from "react";
import { NavLink, Outlet, useLocation } from "react-router-dom";
import { useAuth } from "@/context/AuthContext";
import type { AppRole } from "@/lib/types";

interface NavItem { to: string; label: string; icon: ReactNode; end?: boolean }

const NAV: Record<AppRole, NavItem[]> = {
  peserta: [
    { to: "/peserta", label: "Dashboard", icon: <LayoutDashboard className="h-5 w-5" />, end: true },
    { to: "/peserta/target", label: "Target & Peta SKB", icon: <Crosshair className="h-5 w-5" /> },
    { to: "/peserta/paket", label: "Paket Latihan", icon: <Package className="h-5 w-5" /> },
    { to: "/peserta/riwayat", label: "Riwayat Ujian", icon: <History className="h-5 w-5" /> },
    { to: "/peserta/ranking", label: "Ranking", icon: <Trophy className="h-5 w-5" /> },
  ],
  guru: [
    { to: "/guru", label: "Dashboard", icon: <LayoutDashboard className="h-5 w-5" />, end: true },
    { to: "/guru/peserta", label: "Peserta Bimbingan", icon: <Users className="h-5 w-5" /> },
    { to: "/guru/ranking", label: "Ranking", icon: <Trophy className="h-5 w-5" /> },
  ],
  super_admin: [
    { to: "/admin", label: "Dashboard", icon: <LayoutDashboard className="h-5 w-5" />, end: true },
    { to: "/admin/pengguna", label: "Pengguna & Kode Akses", icon: <Users className="h-5 w-5" /> },
    { to: "/admin/paket", label: "Paket Soal", icon: <Package className="h-5 w-5" /> },
    { to: "/admin/bank-soal", label: "Bank Soal", icon: <BookOpenCheck className="h-5 w-5" /> },
    { to: "/admin/impor", label: "Impor Soal", icon: <Upload className="h-5 w-5" /> },
    { to: "/admin/hasil", label: "Hasil & Laporan", icon: <FileSpreadsheet className="h-5 w-5" /> },
    { to: "/admin/ranking", label: "Leaderboard", icon: <Trophy className="h-5 w-5" /> },
    { to: "/admin/pengaturan", label: "Pengaturan Ujian", icon: <Settings className="h-5 w-5" /> },
  ],
};

const ROLE_LABEL: Record<AppRole, string> = { super_admin: "Super Admin", guru: "Guru / Mentor", peserta: "Peserta" };

export function Logo({ light = false }: { light?: boolean }) {
  return (
    <div className="flex items-center gap-2.5">
      <svg viewBox="0 0 64 64" className="h-9 w-9 shrink-0" aria-hidden>
        <rect width="64" height="64" rx="14" fill={light ? "#ffffff" : "#142B4A"} />
        <path d="M18 40 L32 16 L46 40 Z" fill="none" stroke="#EAB54A" strokeWidth="5" strokeLinejoin="round" />
        <circle cx="32" cy="44" r="5" fill="#2563EB" />
      </svg>
      <div className="leading-tight">
        <div className={clsx("text-base font-extrabold tracking-tight", light ? "text-white" : "text-navy")}>GO ASN <span className="text-gold">2026</span></div>
        <div className={clsx("text-[11px] font-medium", light ? "text-white/70" : "text-slate-500")}>Simulasi CAT CPNS · by <span className="font-bold tracking-wider text-gold">BUNIEDU</span></div>
      </div>
    </div>
  );
}

export default function AppLayout() {
  const { account, signOut } = useAuth();
  const [open, setOpen] = useState(false);
  const location = useLocation();
  const role = account?.role ?? "peserta";
  const items = NAV[role];
  const current = items.find((i) => (i.end ? location.pathname === i.to : location.pathname.startsWith(i.to)));

  const nav = (
    <nav className="flex flex-1 flex-col gap-1 px-3">
      {items.map((it) => (
        <NavLink key={it.to} to={it.to} end={it.end} onClick={() => setOpen(false)}
          className={({ isActive }) => clsx(
            "flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-semibold transition",
            isActive ? "bg-white/15 text-white shadow-inner ring-1 ring-white/10" : "text-white/70 hover:bg-white/5 hover:text-white",
          )}>
          {it.icon}
          {it.label}
        </NavLink>
      ))}
    </nav>
  );

  const userBox = (
    <div className="m-3 rounded-2xl bg-white/5 p-3 ring-1 ring-white/10">
      <div className="flex items-center gap-3">
        <div className="flex h-9 w-9 items-center justify-center rounded-full bg-gold text-sm font-bold text-navy">
          {(account?.full_name ?? "?").trim().charAt(0).toUpperCase()}
        </div>
        <div className="min-w-0">
          <div className="truncate text-sm font-semibold text-white">{account?.full_name}</div>
          <div className="text-xs text-white/60">{ROLE_LABEL[role]}</div>
        </div>
      </div>
      <button onClick={signOut} className="mt-3 flex w-full items-center justify-center gap-2 rounded-xl bg-white/10 px-3 py-2 text-sm font-semibold text-white hover:bg-white/20">
        <LogOut className="h-4 w-4" /> Keluar
      </button>
    </div>
  );

  return (
    <div className="min-h-screen lg:flex">
      {/* Sidebar desktop */}
      <aside className="sticky top-0 hidden h-screen w-72 shrink-0 flex-col bg-navy lg:flex">
        <div className="px-6 py-6"><Logo light /></div>
        {nav}
        {userBox}
      </aside>

      {/* Header mobile */}
      <header className="sticky top-0 z-30 flex items-center justify-between bg-navy px-4 py-3 lg:hidden">
        <Logo light />
        <button onClick={() => setOpen(true)} className="rounded-lg p-2 text-white hover:bg-white/10" aria-label="Buka menu">
          <Menu className="h-6 w-6" />
        </button>
      </header>
      {open && (
        <div className="fixed inset-0 z-40 lg:hidden">
          <div className="absolute inset-0 bg-navy-900/60" onClick={() => setOpen(false)} />
          <aside className="absolute inset-y-0 left-0 flex w-72 flex-col bg-navy">
            <div className="flex items-center justify-between px-5 py-5">
              <Logo light />
              <button onClick={() => setOpen(false)} className="rounded-lg p-1.5 text-white hover:bg-white/10" aria-label="Tutup menu"><X className="h-5 w-5" /></button>
            </div>
            {nav}
            {userBox}
          </aside>
        </div>
      )}

      <main className="min-w-0 flex-1">
        <div className="mx-auto max-w-7xl px-4 py-6 sm:px-6 lg:px-8 lg:py-8">
          <div className="mb-1 hidden items-center gap-2 text-xs font-semibold uppercase tracking-wider text-slate-400 lg:flex">
            {role === "super_admin" ? <ClipboardList className="h-3.5 w-3.5" /> : role === "guru" ? <GraduationCap className="h-3.5 w-3.5" /> : <BarChart3 className="h-3.5 w-3.5" />}
            {ROLE_LABEL[role]} {current ? `· ${current.label}` : ""}
          </div>
          <Outlet />
        </div>
      </main>
    </div>
  );
}
