import clsx from "clsx";

/** Nama brand pemilik platform. Ubah di sini bila ingin mengganti tulisan brand. */
export const BRAND_NAME = "BUNIEDU";

/** Tulisan brand BUNIEDU (wordmark). */
export function BrandWordmark({ light = false, size = "md", className }: { light?: boolean; size?: "sm" | "md" | "lg"; className?: string }) {
  return (
    <span
      className={clsx(
        "inline-flex items-center gap-2 font-extrabold tracking-[0.18em]",
        size === "sm" && "text-xs",
        size === "md" && "text-sm",
        size === "lg" && "text-2xl sm:text-3xl",
        light ? "text-white" : "text-navy",
        className,
      )}
      aria-label={BRAND_NAME}
    >
      <svg viewBox="0 0 24 24" className={clsx(size === "lg" ? "h-7 w-7" : "h-4 w-4")} aria-hidden>
        <path d="M12 3 2 8l10 5 8-4v6h2V8L12 3Z" fill="#EAB54A" />
        <path d="M6 11.2V15c0 1.7 2.7 3 6 3s6-1.3 6-3v-3.8l-6 3-6-3Z" fill={light ? "#ffffff" : "#2563EB"} />
      </svg>
      <span>
        BUNI<span className="text-gold">EDU</span>
      </span>
    </span>
  );
}

/** Ilustrasi halaman awal: peserta mengerjakan simulasi CAT di laptop. */
export function HeroIllustration({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 520 380" className={className} role="img" aria-label="Ilustrasi peserta mengerjakan simulasi CAT di laptop">
      {/* latar */}
      <circle cx="270" cy="190" r="165" fill="#2563EB" opacity="0.18" />
      <rect x="40" y="300" width="440" height="14" rx="7" fill="#ffffff" opacity="0.12" />

      {/* kartu nilai melayang */}
      <g transform="translate(388 28)">
        <rect width="120" height="86" rx="14" fill="#ffffff" />
        <text x="14" y="26" fontSize="11" fill="#64748b" fontFamily="inherit">Nilai SKD</text>
        <text x="14" y="54" fontSize="24" fontWeight="800" fill="#142B4A" fontFamily="inherit">482</text>
        <rect x="14" y="64" width="92" height="8" rx="4" fill="#e2e8f0" />
        <rect x="14" y="64" width="78" height="8" rx="4" fill="#10b981" />
      </g>
      {/* kartu timer */}
      <g transform="translate(28 96)">
        <rect width="118" height="52" rx="14" fill="#ffffff" />
        <circle cx="26" cy="26" r="12" fill="none" stroke="#2563EB" strokeWidth="3" />
        <path d="M26 19v7l5 3" stroke="#2563EB" strokeWidth="3" strokeLinecap="round" fill="none" />
        <text x="46" y="31" fontSize="15" fontWeight="700" fill="#142B4A" fontFamily="inherit">99:59</text>
      </g>
      {/* centang */}
      <g transform="translate(60 190)">
        <rect width="88" height="40" rx="12" fill="#EAB54A" />
        <path d="M24 20l8 8 16-16" stroke="#142B4A" strokeWidth="4" strokeLinecap="round" strokeLinejoin="round" fill="none" />
        <rect x="56" y="16" width="20" height="8" rx="4" fill="#142B4A" opacity="0.4" />
      </g>

      {/* meja */}
      <rect x="120" y="268" width="300" height="12" rx="6" fill="#EAB54A" />
      <rect x="140" y="280" width="10" height="26" fill="#EAB54A" opacity="0.7" />
      <rect x="390" y="280" width="10" height="26" fill="#EAB54A" opacity="0.7" />

      {/* laptop */}
      <rect x="178" y="160" width="170" height="108" rx="10" fill="#0D1D33" />
      <rect x="188" y="170" width="150" height="88" rx="5" fill="#ffffff" />
      <rect x="198" y="180" width="70" height="8" rx="4" fill="#142B4A" />
      {[0, 1, 2, 3].map((i) => (
        <g key={i}>
          <circle cx="204" cy={202 + i * 14} r="4" fill={i === 1 ? "#2563EB" : "#cbd5e1"} />
          <rect x="214" y={198 + i * 14} width={i === 1 ? 96 : 80 + i * 6} height="7" rx="3.5" fill={i === 1 ? "#bfd3fb" : "#e2e8f0"} />
        </g>
      ))}
      <path d="M160 268h206l-14-8H174Z" fill="#1C3A63" />

      {/* peserta */}
      <circle cx="398" cy="178" r="22" fill="#F2C9A0" />
      <path d="M376 172c0-16 10-26 23-26s22 9 22 22c-6-6-14-8-22-7-10 1-17 5-23 11Z" fill="#142B4A" />
      <path d="M360 268c0-38 16-62 38-62s40 24 40 62Z" fill="#2563EB" />
      <path d="M372 236l-26 16" stroke="#F2C9A0" strokeWidth="11" strokeLinecap="round" />
      <rect x="388" y="206" width="20" height="10" rx="3" fill="#ffffff" opacity="0.85" />

      {/* buku */}
      <rect x="128" y="246" width="46" height="10" rx="3" fill="#2563EB" />
      <rect x="132" y="236" width="40" height="10" rx="3" fill="#ffffff" />
      <rect x="126" y="256" width="50" height="12" rx="3" fill="#EAB54A" />
    </svg>
  );
}
