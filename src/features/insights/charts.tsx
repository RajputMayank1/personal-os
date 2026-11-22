"use client";

import { Bar, BarChart, CartesianGrid, Legend, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";

const axis = { stroke: "var(--muted)", fontSize: 11, tickLine: false, axisLine: false } as const;
const tooltip = {
  contentStyle: { background: "var(--surface)", border: "1px solid var(--border)", borderRadius: 8, fontSize: 12 },
  labelStyle: { color: "var(--text)" },
};

const short = (d: string) =>
  new Date(`${d}T00:00:00Z`).toLocaleDateString("en-IN", { day: "numeric", month: "short", timeZone: "UTC" });

export function MoodChart({ data }: { data: { date: string; mood: number | null; energy: number | null; stress: number | null }[] }) {
  return (
    <ResponsiveContainer width="100%" height={220}>
      <LineChart data={data} margin={{ top: 8, right: 8, left: -24, bottom: 0 }}>
        <CartesianGrid stroke="var(--border)" vertical={false} />
        <XAxis dataKey="date" tickFormatter={short} {...axis} minTickGap={16} />
        <YAxis domain={[1, 5]} ticks={[1, 2, 3, 4, 5]} {...axis} />
        <Tooltip {...tooltip} labelFormatter={(d) => short(String(d))} />
        <Legend wrapperStyle={{ fontSize: 12 }} />
        <Line type="monotone" dataKey="mood" name="Mood" stroke="var(--accent)" strokeWidth={2} dot={{ r: 2.5 }} connectNulls={false} isAnimationActive={false} />
        <Line type="monotone" dataKey="energy" name="Energy" stroke="var(--good)" strokeWidth={2} dot={{ r: 2.5 }} connectNulls={false} isAnimationActive={false} />
        <Line type="monotone" dataKey="stress" name="Stress" stroke="var(--warn)" strokeWidth={1.5} strokeDasharray="4 3" dot={{ r: 2 }} connectNulls={false} isAnimationActive={false} />
      </LineChart>
    </ResponsiveContainer>
  );
}

export function BarsChart({
  data,
  dataKey,
  name,
  format,
  currency = "INR",
}: {
  data: Record<string, number | string | null>[];
  dataKey: string;
  name: string;
  format?: "money" | "hours";
  currency?: string;
}) {
  const fmt = (v: unknown) =>
    v === null || v === undefined
      ? "Not logged"
      : format === "money"
        ? new Intl.NumberFormat("en-IN", { style: "currency", currency, maximumFractionDigits: 0 }).format(Number(v))
        : format === "hours"
          ? `${v} h`
          : String(v);
  return (
    <ResponsiveContainer width="100%" height={200}>
      <BarChart data={data} margin={{ top: 8, right: 8, left: -12, bottom: 0 }}>
        <CartesianGrid stroke="var(--border)" vertical={false} />
        <XAxis dataKey="date" tickFormatter={short} {...axis} minTickGap={16} />
        <YAxis {...axis} />
        <Tooltip {...tooltip} cursor={{ fill: "var(--surface-2)" }} labelFormatter={(d) => short(String(d))} formatter={(v) => [fmt(v), name]} />
        <Bar dataKey={dataKey} name={name} fill="var(--accent)" radius={[3, 3, 0, 0]} isAnimationActive={false} />
      </BarChart>
    </ResponsiveContainer>
  );
}
