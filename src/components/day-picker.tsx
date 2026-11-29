"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { CalendarDays, ChevronLeft, ChevronRight } from "lucide-react";
import { addDays } from "@/lib/calc/dates";
import { cn } from "@/components/ui";

/**
 * Where a day lives. "history" opens the full day page (/history/2026-11-20);
 * any other value is a page that takes ?date= (today drops the query).
 */
export type DayBase = "history" | `/${string}`;

export function dayHref(base: DayBase, date: string, today: string) {
  if (base === "history") return `/history/${date}`;
  return date === today ? base : `${base}?date=${date}`;
}

const btn = "inline-flex h-9 items-center gap-1 rounded-lg border border-border px-2.5 text-sm hover:bg-surface-2";

/** Previous / next day, a calendar to jump to any past day, and back to today. */
export function DayPicker({ date, today, base, className }: { date: string; today: string; base: DayBase; className?: string }) {
  const router = useRouter();
  const go = (d: string) => router.push(dayHref(base, d, today));
  return (
    <nav aria-label="Choose a day" className={cn("flex flex-wrap items-center gap-2", className)}>
      <Link className={btn} href={dayHref(base, addDays(date, -1), today)} aria-label="Previous day">
        <ChevronLeft className="size-4" />
        <span className="hidden sm:inline">Previous</span>
      </Link>
      <input
        type="date"
        aria-label="Pick a day"
        value={date}
        max={today}
        onChange={(e) => {
          const d = e.target.value;
          if (/^\d{4}-\d{2}-\d{2}$/.test(d) && d <= today) go(d);
        }}
        className="h-9 rounded-lg border border-border bg-surface/80 px-2.5 text-sm outline-none focus:border-accent focus:ring-3 focus:ring-accent/15"
      />
      {date < today ? (
        <>
          <Link className={btn} href={dayHref(base, addDays(date, 1), today)} aria-label="Next day">
            <span className="hidden sm:inline">Next</span>
            <ChevronRight className="size-4" />
          </Link>
          <Link className={cn(btn, "text-accent")} href={dayHref(base, today, today)}>
            Today
          </Link>
        </>
      ) : (
        <span className={cn(btn, "pointer-events-none opacity-40")} aria-hidden>
          <span className="hidden sm:inline">Next</span>
          <ChevronRight className="size-4" />
        </span>
      )}
    </nav>
  );
}

/** A small "log a day you missed" button: opens a calendar and goes to that day's page. */
export function PastDayButton({ today, label = "Log a past day" }: { today: string; label?: string }) {
  const router = useRouter();
  return (
    <label className={cn(btn, "relative cursor-pointer")}>
      <CalendarDays className="size-4 text-accent" />
      <span>{label}</span>
      <input
        type="date"
        aria-label={label}
        max={addDays(today, -1)}
        onChange={(e) => {
          const d = e.target.value;
          if (/^\d{4}-\d{2}-\d{2}$/.test(d) && d <= today) router.push(`/history/${d}`);
        }}
        onClick={(e) => {
          try {
            (e.currentTarget as HTMLInputElement & { showPicker?: () => void }).showPicker?.();
          } catch {}
        }}
        className="absolute inset-0 cursor-pointer opacity-0"
      />
    </label>
  );
}
