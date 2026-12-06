"use client";

import { useMemo, useState, useTransition } from "react";
import Link from "next/link";
import { Sparkles, X } from "lucide-react";
import { Button, cn, inputClass } from "@/components/ui";
import { FormMessage } from "@/components/form-bits";
import { EXPENSE_CATEGORIES, INCOME_CATEGORIES, formatMoney } from "@/lib/calc/finance";
import { parseLog, type HabitRef, type LogItem, type Parsed } from "@/lib/quicklog/parse";
import type { Account, ActionResult } from "@/lib/types";
import { saveQuickLog, understandWithAI } from "./actions";
import { OFFLINE_SAVED, isNetworkError, keepForLater } from "@/lib/outbox";

const FEEL = ["", "very low", "low", "okay", "good", "great"];
const ENERGY = ["", "drained", "low", "okay", "good", "full"];
const STRESS = ["", "calm", "mild", "some", "high", "very high"];

function view(i: LogItem, money: (n: number) => string): { icon: string; title: string; where: string } {
  switch (i.kind) {
    case "expense":
      return { icon: "💸", title: `${money(i.amount)}${i.description ? ` · ${i.description}` : ""}`, where: "Money out" };
    case "income":
      return { icon: "💰", title: `${money(i.amount)}${i.description ? ` · ${i.description}` : ""}`, where: "Money in" };
    case "water":
      return { icon: "💧", title: `${i.ml >= 1000 ? `${i.ml / 1000} L` : `${i.ml} ml`} of water`, where: "Health" };
    case "steps":
      return { icon: "👟", title: `${i.steps.toLocaleString("en-IN")} steps`, where: "Health" };
    case "weight":
      return { icon: "⚖️", title: `${i.kg} kg`, where: "Health" };
    case "sleep":
      return { icon: "😴", title: i.bedtime && i.wake_time ? `Slept ${i.bedtime} to ${i.wake_time}` : i.bedtime ? `Went to bed at ${i.bedtime}` : `Woke up at ${i.wake_time}`, where: "Check-in" };
    case "mood":
      return { icon: "🙂", title: `Mood: ${FEEL[i.value]}`, where: "Check-in" };
    case "energy":
      return { icon: "⚡", title: `Energy: ${ENERGY[i.value]}`, where: "Check-in" };
    case "stress":
      return { icon: "🌡️", title: `Stress: ${STRESS[i.value]}`, where: "Check-in" };
    case "workout":
      return { icon: "🏃", title: i.text, where: "Workout, and a win in your journal" };
    case "habit":
      return { icon: "✅", title: i.name, where: "Habit done today" };
    case "task":
      return { icon: "📌", title: i.title, where: "Today's top 3" };
    case "win":
      return { icon: "🏆", title: i.text, where: "Journal: wins" };
    case "grateful":
      return { icon: "🙏", title: i.text, where: "Journal: grateful for" };
    case "note":
      return { icon: "📝", title: i.text, where: "Journal: notes" };
  }
}

const EXAMPLES = ["ran 5k, felt great, spent 200 on lunch", "slept 11:30 to 6:45, drank 3 glasses of water", "uber 250, todo: call the bank", "weight 72.4, grateful for mom's food"];

/** Type a line about your day; see what the app understood; save it all in one tap. */
export function QuickLog({
  habits,
  accounts,
  currency,
  ai,
  autoFocus,
  onSaved,
}: {
  habits: HabitRef[];
  accounts: Account[];
  currency: string;
  ai: boolean;
  autoFocus?: boolean;
  onSaved?: () => void;
}) {
  const [text, setText] = useState("");
  const [aiParsed, setAiParsed] = useState<{ text: string; parsed: Parsed } | null>(null);
  const [off, setOff] = useState<Set<number>>(new Set());
  const [notes, setNotes] = useState<Set<number>>(new Set());
  const [cats, setCats] = useState<Record<number, string>>({});
  const live = accounts.filter((a) => !a.archived);
  const [account, setAccount] = useState<string>(live[0]?.id ?? "");
  const [result, setResult] = useState<ActionResult | null>(null);
  const [saving, startSave] = useTransition();
  const [thinking, startAi] = useTransition();
  const money = (n: number) => formatMoney(n, currency);

  const parsed = useMemo(() => (aiParsed && aiParsed.text === text ? aiParsed.parsed : parseLog(text, { habits })), [text, habits, aiParsed]);
  const type = (t: string) => {
    setText(t);
    setOff(new Set());
    setNotes(new Set());
    setCats({});
    setResult(null);
  };
  const toggle = (set: Set<number>, i: number) => {
    const n = new Set(set);
    if (n.has(i)) n.delete(i);
    else n.add(i);
    return n;
  };

  const chosen: LogItem[] = [
    ...parsed.items
      .map((full, i) => {
        const { source, ...it } = full;
        void source;
        return (it.kind === "expense" || it.kind === "income") && cats[i] ? ({ ...it, category: cats[i] } as LogItem) : (it as LogItem);
      })
      .filter((_, i) => !off.has(i)),
    ...parsed.unknown.filter((_, i) => notes.has(i)).map((u): LogItem => ({ kind: "note", text: u })),
  ];
  const hasMoney = chosen.some((i) => i.kind === "expense" || i.kind === "income");

  const save = () =>
    startSave(async () => {
      let r: ActionResult;
      const since = Date.now();
      try {
        r = await saveQuickLog({ accountId: account || null, items: chosen });
      } catch (e) {
        r =
          isNetworkError(e) && (await keepForLater(since))
            ? { ok: true, message: OFFLINE_SAVED }
            : { ok: false, error: navigator.onLine ? "Couldn't save. Please try again." : "You're offline. Nothing was saved." };
      }
      setResult(r);
      if (r.ok) {
        setText("");
        setAiParsed(null);
        onSaved?.();
      }
    });

  const askAi = () =>
    startAi(async () => {
      const r = await understandWithAI(text, habits).catch(() => ({ ok: false as const, error: "Couldn't reach the AI." }));
      if (r.ok) {
        setAiParsed({ text, parsed: r.parsed });
        setOff(new Set());
        setNotes(new Set());
        setCats({});
      } else setResult({ ok: false, error: r.error });
    });

  return (
    <div className="space-y-3">
      <textarea
        value={text}
        onChange={(e) => type(e.target.value)}
        rows={2}
        maxLength={2000}
        autoFocus={autoFocus}
        placeholder="What happened today? e.g. ran 5k, felt great, spent 200 on lunch"
        aria-label="Quick log"
        className={cn(inputClass, "resize-none text-base")}
        onKeyDown={(e) => {
          if (e.key === "Enter" && (e.metaKey || e.ctrlKey) && chosen.length) save();
        }}
      />
      {!text && (
        <div className="flex flex-wrap gap-1.5">
          {EXAMPLES.map((ex) => (
            <button key={ex} type="button" onClick={() => type(ex)} className="rounded-full bg-surface-2 px-2.5 py-1 text-xs text-muted hover:text-text">
              {ex}
            </button>
          ))}
        </div>
      )}

      {text.trim() && (
        <div className="space-y-1.5" aria-live="polite">
          {parsed.items.length > 0 && <p className="text-xs font-medium text-muted">{aiParsed?.text === text ? "The AI understood" : "Understood"}. Untick anything that&apos;s wrong.</p>}
          <ul className="space-y-1.5">
            {parsed.items.map((it, i) => {
              const v = view(it, money);
              const on = !off.has(i);
              return (
                <li key={`i${i}`} className={cn("flex items-center gap-2 rounded-lg border px-2.5 py-2 text-sm", on ? "border-border" : "border-dashed border-border opacity-50")}>
                  <input type="checkbox" checked={on} onChange={() => setOff(toggle(off, i))} aria-label={`Save ${v.title}`} className="size-4 accent-[var(--color-accent)]" />
                  <span aria-hidden>{v.icon}</span>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-medium">{v.title}</span>
                    <span className="block text-xs text-muted">{v.where}</span>
                  </span>
                  {(it.kind === "expense" || it.kind === "income") && on && (
                    <select
                      value={cats[i] ?? it.category}
                      onChange={(e) => setCats({ ...cats, [i]: e.target.value })}
                      aria-label="Category"
                      className="h-8 rounded-md border border-border bg-surface px-1.5 text-xs"
                    >
                      {(it.kind === "expense" ? EXPENSE_CATEGORIES : INCOME_CATEGORIES).map((c) => (
                        <option key={c}>{c}</option>
                      ))}
                    </select>
                  )}
                </li>
              );
            })}
            {parsed.unknown.map((u, i) => (
              <li key={`u${i}`} className="flex items-center gap-2 rounded-lg border border-dashed border-border px-2.5 py-2 text-sm">
                <span aria-hidden>❔</span>
                <span className="min-w-0 flex-1">
                  <span className="block truncate">“{u}”</span>
                  <span className="block text-xs text-muted">
                    {/slept|sleep/i.test(u) ? "Add times, like “slept 11pm to 6:30am”" : "Not sure where this goes"}
                  </span>
                </span>
                <label className="flex shrink-0 items-center gap-1 text-xs text-muted">
                  <input type="checkbox" checked={notes.has(i)} onChange={() => setNotes(toggle(notes, i))} className="size-4" />
                  Save as note
                </label>
              </li>
            ))}
          </ul>
        </div>
      )}

      {text.trim() && hasMoney && live.length > 1 && (
        <label className="flex items-center gap-2 text-xs text-muted">
          Money from
          <select value={account} onChange={(e) => setAccount(e.target.value)} className="h-8 rounded-md border border-border bg-surface px-1.5 text-xs text-text">
            {live.map((a) => (
              <option key={a.id} value={a.id}>
                {a.name}
              </option>
            ))}
          </select>
        </label>
      )}
      {text.trim() && hasMoney && live.length === 0 && (
        <p className="text-xs text-bad">
          Add an account under{" "}
          <Link href="/money#accounts" className="underline">
            Money
          </Link>{" "}
          to save spending.
        </p>
      )}

      {text.trim() && (
        <div className="flex flex-wrap items-center gap-2">
          <Button onClick={save} disabled={saving || chosen.length === 0}>
            {saving ? "Saving…" : chosen.length ? `Save ${chosen.length} ${chosen.length === 1 ? "thing" : "things"}` : "Nothing to save"}
          </Button>
          {ai && parsed.unknown.length > 0 && aiParsed?.text !== text && (
            <Button variant="secondary" onClick={askAi} disabled={thinking}>
              <Sparkles className="size-4" /> {thinking ? "Reading…" : "Ask AI to read it"}
            </Button>
          )}
          <Button variant="ghost" onClick={() => type("")} aria-label="Clear">
            <X className="size-4" />
          </Button>
        </div>
      )}
      <FormMessage state={result} />
    </div>
  );
}
