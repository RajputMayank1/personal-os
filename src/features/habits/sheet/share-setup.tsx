"use client";

import Link from "next/link";
import { useMemo, useState } from "react";
import { Check, Copy, Share2 } from "lucide-react";
import { Button, cn, inputClass } from "@/components/ui";
import { toast } from "@/components/toast";
import { describeDays, type Habit } from "@/lib/calc/habits";
import { colorOf, TIMES } from "@/lib/habits/templates";
import type { HabitProperty } from "@/lib/habits/properties";
import { buildSetup, encodeSetup, setupLink } from "@/lib/habits/share-code";

/** Pick habits, name the template, and share it as a link or a code. */
export function ShareSetup({ habits, props }: { habits: Habit[]; props: HabitProperty[] }) {
  const [picked, setPicked] = useState<Set<string>>(() => new Set(habits.map((h) => h.id)));
  const [title, setTitle] = useState("My habit routine");
  const [by, setBy] = useState("");
  const [copied, setCopied] = useState<"link" | "code" | null>(null);

  const chosen = habits.filter((h) => picked.has(h.id));
  const setup = useMemo(() => (chosen.length ? buildSetup(title, by, chosen, props) : null), [chosen, title, by, props]);
  const link = setup && typeof window !== "undefined" ? setupLink(window.location.origin, setup) : "";
  const sharedCols = props.filter((p) => p.type === "select" || p.type === "checkbox");

  if (!habits.length) {
    return (
      <p className="rounded-2xl border border-dashed border-border p-6 text-center text-sm text-muted">
        Add a few habits first, then come back to share them. <Link href="/habits/explore" className="text-accent">Find ideas</Link>
      </p>
    );
  }

  const copy = async (what: "link" | "code") => {
    if (!setup) return;
    try {
      await navigator.clipboard.writeText(what === "link" ? link : encodeSetup(setup));
      setCopied(what);
      toast(what === "link" ? "Link copied" : "Code copied");
      setTimeout(() => setCopied(null), 2000);
    } catch {
      toast("Couldn't copy. Press and hold the link to copy it.", { tone: "error" });
    }
  };
  const share = async () => {
    if (!setup) return;
    const text = `${setup.title}: ${chosen.length} habits${setup.by ? ` from ${setup.by}` : ""}. Add them to your tracker:`;
    if (navigator.share) {
      try {
        await navigator.share({ title: setup.title, text, url: link });
      } catch {
        /* closed the share sheet */
      }
    } else copy("link");
  };

  return (
    <div className="grid gap-4 lg:grid-cols-2">
      <section className="glass space-y-3 rounded-2xl border p-4">
        <label className="block space-y-1">
          <span className="text-xs font-medium text-muted">Template name</span>
          <input className={inputClass} value={title} maxLength={60} onChange={(e) => setTitle(e.target.value)} placeholder="Exam month routine" />
        </label>
        <label className="block space-y-1">
          <span className="text-xs font-medium text-muted">Your name (optional)</span>
          <input className={inputClass} value={by} maxLength={40} onChange={(e) => setBy(e.target.value)} placeholder="Shown as “from …”" />
        </label>
        <div className="flex items-center justify-between">
          <span className="text-xs font-medium text-muted">
            Habits to include ({chosen.length} of {habits.length})
          </span>
          <button type="button" className="text-xs text-accent" onClick={() => setPicked(chosen.length === habits.length ? new Set() : new Set(habits.map((h) => h.id)))}>
            {chosen.length === habits.length ? "Untick all" : "Tick all"}
          </button>
        </div>
        <ul className="space-y-1.5">
          {habits.map((h) => {
            const on = picked.has(h.id);
            return (
              <li key={h.id}>
                <label className={cn("flex cursor-pointer items-center gap-2.5 rounded-lg border px-2.5 py-2 text-sm", on ? cn(colorOf(h.color).border, colorOf(h.color).soft) : "border-border")}>
                  <input
                    type="checkbox"
                    checked={on}
                    onChange={() => {
                      const next = new Set(picked);
                      if (on) next.delete(h.id);
                      else next.add(h.id);
                      setPicked(next);
                    }}
                    className="size-4 accent-[var(--accent)]"
                  />
                  <span aria-hidden>{h.emoji || "✨"}</span>
                  <span className="min-w-0 flex-1 truncate">{h.name}</span>
                  <span className="shrink-0 text-[11px] text-muted">{describeDays(h.days, h.per_week)}</span>
                </label>
              </li>
            );
          })}
        </ul>
      </section>

      <section className="glass space-y-3 rounded-2xl border p-4">
        <h2 className="text-sm font-semibold">Preview</h2>
        {setup ? (
          <div className="rounded-xl border border-border bg-surface p-3">
            <div className="font-semibold">{setup.title}</div>
            <div className="text-xs text-muted">
              {setup.h.length} {setup.h.length === 1 ? "habit" : "habits"}
              {setup.by ? ` · from ${setup.by}` : ""}
            </div>
            <ul className="mt-2 space-y-1 text-sm">
              {setup.h.map((h) => (
                <li key={h.n} className="flex items-center gap-2">
                  <span aria-hidden>{h.e || "✨"}</span>
                  <span className="min-w-0 flex-1 truncate">{h.n}</span>
                  <span className="text-[11px] text-muted">{TIMES.find((t) => t.id === h.t)?.label}</span>
                </li>
              ))}
            </ul>
          </div>
        ) : (
          <p className="text-sm text-muted">Tick at least one habit.</p>
        )}
        <p className="text-xs text-muted">
          Shared: names, icons, days, time of day, daily goals and colours
          {sharedCols.length ? `, and your ${sharedCols.map((p) => p.name).join(", ")} ${sharedCols.length === 1 ? "column" : "columns"}` : ""}. Never shared: ticks, streaks, money and text or number columns.
        </p>
        <div className="flex flex-wrap gap-2">
          <Button type="button" onClick={share} disabled={!setup}>
            <Share2 className="size-4" /> Share link
          </Button>
          <Button type="button" variant="secondary" onClick={() => copy("link")} disabled={!setup}>
            {copied === "link" ? <Check className="size-4" /> : <Copy className="size-4" />} Copy link
          </Button>
          <Button type="button" variant="secondary" onClick={() => copy("code")} disabled={!setup}>
            {copied === "code" ? <Check className="size-4" /> : <Copy className="size-4" />} Copy code
          </Button>
        </div>
        <p className="text-xs text-muted">The template lives in the link itself, so it isn&apos;t saved anywhere and can&apos;t be changed later. Share a new link after changing your habits.</p>
      </section>
    </div>
  );
}
