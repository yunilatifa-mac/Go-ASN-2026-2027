import {
  Bar, BarChart, CartesianGrid, Cell, Legend, Line, LineChart, ReferenceLine, ResponsiveContainer, Tooltip, XAxis, YAxis,
} from "recharts";
import type { CompetencyAgg } from "@/lib/analysis";
import { SUBTEST_COLORS } from "@/lib/format";
import type { Subtest } from "@/lib/types";

const axis = { fontSize: 12, fill: "#64748b" };

export function ScoreTrendChart({ data, height = 260 }: {
  data: { label: string; total: number; twk?: number | null; tiu?: number | null; tkp?: number | null }[]; height?: number;
}) {
  return (
    <ResponsiveContainer width="100%" height={height}>
      <LineChart data={data} margin={{ top: 10, right: 34, left: -10, bottom: 0 }}>
        <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" />
        <XAxis dataKey="label" tick={axis} tickLine={false} axisLine={{ stroke: "#e2e8f0" }} />
        <YAxis tick={axis} tickLine={false} axisLine={false} domain={[0, 550]} ticks={[0, 110, 220, 330, 440, 550]} />
        <Tooltip contentStyle={{ borderRadius: 12, border: "1px solid #e2e8f0" }} />
        <Legend wrapperStyle={{ fontSize: 12 }} />
        <ReferenceLine y={311} stroke="#EAB54A" strokeDasharray="4 4" label={{ value: "311", fontSize: 11, fill: "#B07D17", position: "right" }} />
        <Line type="monotone" dataKey="total" name="Total SKD" stroke="#142B4A" strokeWidth={3} dot={{ r: 3 }} />
        <Line type="monotone" dataKey="twk" name="TWK" stroke={SUBTEST_COLORS.TWK} strokeWidth={1.5} dot={false} />
        <Line type="monotone" dataKey="tiu" name="TIU" stroke="#64748b" strokeWidth={1.5} dot={false} />
        <Line type="monotone" dataKey="tkp" name="TKP" stroke={SUBTEST_COLORS.TKP} strokeWidth={1.5} dot={false} />
      </LineChart>
    </ResponsiveContainer>
  );
}

/** Perbandingan TWK/TIU/TKP dalam persen terhadap nilai maksimal, dengan penanda ambang batas umum. */
export function SubtestCompareChart({ items, height = 240 }: {
  items: { subtest: Subtest; value: number; max: number; passing?: number | null }[]; height?: number;
}) {
  const data = items.map((i) => ({
    name: i.subtest,
    persen: i.max ? Math.round((i.value / i.max) * 1000) / 10 : 0,
    ambang: i.passing && i.max ? Math.round((i.passing / i.max) * 1000) / 10 : null,
    nilai: i.value,
    max: i.max,
  }));
  return (
    <ResponsiveContainer width="100%" height={height}>
      <BarChart data={data} margin={{ top: 10, right: 10, left: -18, bottom: 0 }}>
        <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" vertical={false} />
        <XAxis dataKey="name" tick={axis} tickLine={false} axisLine={{ stroke: "#e2e8f0" }} />
        <YAxis tick={axis} tickLine={false} axisLine={false} domain={[0, 100]} unit="%" />
        <Tooltip
          contentStyle={{ borderRadius: 12, border: "1px solid #e2e8f0" }}
          formatter={(v: number, k: string, p) => (k === "persen" ? [`${p.payload.nilai} / ${p.payload.max} (${v}%)`, "Nilai"] : [`${v}%`, "Ambang batas umum"])}
        />
        <Bar dataKey="persen" radius={[8, 8, 0, 0]} maxBarSize={56}>
          {data.map((d) => <Cell key={d.name} fill={SUBTEST_COLORS[d.name as Subtest]} />)}
        </Bar>
        <Bar dataKey="ambang" fill="#fecaca" radius={[8, 8, 0, 0]} maxBarSize={14} />
      </BarChart>
    </ResponsiveContainer>
  );
}

export function CompetencyChart({ items, height }: { items: CompetencyAgg[]; height?: number }) {
  const data = items.map((i) => ({ name: `${i.subtest} · ${i.materi}`, persen: i.percent, subtest: i.subtest }));
  return (
    <ResponsiveContainer width="100%" height={height ?? Math.max(180, data.length * 34)}>
      <BarChart data={data} layout="vertical" margin={{ top: 0, right: 24, left: 8, bottom: 0 }}>
        <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" horizontal={false} />
        <XAxis type="number" domain={[0, 100]} tick={axis} unit="%" tickLine={false} axisLine={false} />
        <YAxis type="category" dataKey="name" width={190} tick={{ ...axis, fontSize: 11 }} tickLine={false} axisLine={false} />
        <Tooltip contentStyle={{ borderRadius: 12, border: "1px solid #e2e8f0" }} formatter={(v: number) => [`${v}%`, "Capaian"]} />
        <Bar dataKey="persen" radius={[0, 8, 8, 0]} maxBarSize={18}>
          {data.map((d) => <Cell key={d.name} fill={d.persen < 60 ? "#ef4444" : d.persen < 80 ? "#EAB54A" : SUBTEST_COLORS[d.subtest]} />)}
        </Bar>
      </BarChart>
    </ResponsiveContainer>
  );
}

export function ScoreRing({ value, max, label }: { value: number; max: number; label?: string }) {
  const p = max > 0 ? Math.min(1, value / max) : 0;
  const r = 52;
  const c = 2 * Math.PI * r;
  return (
    <div className="relative h-36 w-36">
      <svg viewBox="0 0 120 120" className="h-full w-full -rotate-90">
        <circle cx="60" cy="60" r={r} fill="none" stroke="#e2e8f0" strokeWidth="12" />
        <circle cx="60" cy="60" r={r} fill="none" stroke="#2563EB" strokeWidth="12" strokeLinecap="round"
          strokeDasharray={c} strokeDashoffset={c * (1 - p)} />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center">
        <span className="text-3xl font-extrabold text-navy">{value}</span>
        <span className="text-xs text-slate-500">{label ?? `dari ${max}`}</span>
      </div>
    </div>
  );
}
