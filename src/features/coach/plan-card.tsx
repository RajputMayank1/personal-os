"use client";

import { useEffect, useState, useTransition } from "react";
import { Check, Sparkles } from "lucide-react";
import { Button, Card, CardTitle, cn } from "@/components/ui";
import { FormMessage } from "@/components/form-bits";
import type { ActionResult } from "@/lib/types";
import type { CoachPlan } from "@/lib/calc/coach";
import { writeCoachPlan } from "./actions";

const key = (week: string) => `coach-done:${week}`;

/** Which steps you've ticked this week; kept on this device only. */
function useDone(week: string) {
  const [done, setDone] = useState<number[]>([]);
  useEffect(() => {
    try {
      const v = JSON.parse(localStorage.getItem(key(week)) ?? "[]");
      if (Array.isArray(v)) setDone(v.filter((x) => typeof x === "number"));
    } catch {
      /* storage blocked: ticks just won't be remembered */
    }
  }, [week]);
  const toggle = (i: number) =>
    setDone((d) => {
      const next = d.includes(i) ? d.filter((x) => x !== i) : [...d, i];
      try {
        localStorage.setItem(key(week), JSON.stringify(next));
      } catch {
        /* ignore */
      }
      return next;
    });
  return { done, toggle };
}

/** The week's plan and insights, from the AI when it has written one, or worked out from your numbers. */
export function CoachPlanCard({ plan: given, week, weekLabel, aiWritten: givenAt, enabled }: { plan: CoachPlan; week: string; weekLabel: string; aiWritten: string | null; enabled: boolean }) {
  const [pending, start] = useTransition();
  const [state, setState] = useState<ActionResult | null>(null);
  const [fresh, setFresh] = useState<{ plan: CoachPlan; at: string } | null>(null);
  // A plan just written here wins until the page's own data catches up with it.
  const newer = fresh && (!givenAt || Date.parse(fresh.at) >= Date.parse(givenAt));
  const plan = newer ? fresh.plan : given;
  const aiWritten = newer ? fresh.at : givenAt;
  const { done, toggle } = useDone(`${week}:${aiWritten ? Date.parse(aiWritten) : "rules"}`);
  const ask = () =>
    start(async () => {
      const r = await writeCoachPlan().catch(() => ({ ok: false as const, error: "Couldn't reach the coach. Please try again." }));
      if (r.ok) {
        setState(null);
        setFresh({ plan: r.plan, at: r.at });
      } else setState(r);
    });

  return (
    <>
      <Card className="border-accent/40">
        <CardTitle
          action={
            enabled && aiWritten ? (
              <button type="button" onClick={ask} disabled={pending} className="text-xs text-accent disabled:opacity-50">
                {pending ? "Writing…" : "Rewrite"}
              </button>
            ) : null
          }
        >
          <span className="inline-flex items-center gap-1.5">
            <Sparkles className="size-4 text-accent" /> Your plan for the week of {weekLabel}
          </span>
        </CardTitle>
        <p className="text-sm leading-relaxed">{plan.summary}</p>
        {plan.focus && (
          <div className="mt-3 rounded-xl bg-accent-soft/60 px-3 py-2.5 text-sm">
            <span className="font-semibold">This week&apos;s focus: </span>
            {plan.focus}
          </div>
        )}
        <ol className="mt-3 divide-y divide-border">
          {plan.plan.map((s, i) => {
            const ticked = done.includes(i);
            return (
              <li key={i} className="flex gap-3 py-2.5">
                <button
                  type="button"
                  onClick={() => toggle(i)}
                  aria-pressed={ticked}
                  aria-label={ticked ? "Mark as not done" : "Mark as done"}
                  className={cn(
                    "mt-0.5 flex size-5 shrink-0 items-center justify-center rounded-md border transition",
                    ticked ? "border-good bg-good text-white" : "border-border hover:border-accent",
                  )}
                >
                  {ticked && <Check className="size-3.5" />}
                </button>
                <div className="min-w-0 flex-1">
                  <p className={cn("text-sm", ticked && "text-muted line-through")}>{s.action}</p>
                  <p className="mt-0.5 text-xs text-muted">
                    <span className="mr-1.5 inline-block rounded-full bg-surface-2 px-2 py-0.5 font-medium text-text">{s.when}</span>
                    <span className="mr-1.5 font-medium">{s.area}</span>
                    {s.why}
                  </p>
                </div>
              </li>
            );
          })}
        </ol>
        {!aiWritten && enabled && (
          <div className="mt-3 space-y-2 border-t border-border pt-3">
            <p className="text-sm text-muted">This plan is worked out from your numbers. The AI coach can read all your logs together and write a more personal one.</p>
            <Button onClick={ask} disabled={pending}>
              <Sparkles className="size-4" /> {pending ? "Writing your plan…" : "Ask the AI coach"}
            </Button>
          </div>
        )}
        <p className="mt-3 text-xs text-muted">
          {aiWritten ? "Written by AI from your numbers. " : ""}Your journal, notes and descriptions are never sent to the AI. Ticks are saved on this
          device.
        </p>
        <FormMessage state={state} />
      </Card>

      {plan.insights.length > 0 && (
        <Card>
          <CardTitle>Insights</CardTitle>
          <ul className="space-y-3">
            {plan.insights.map((x, i) => (
              <li key={i} className="text-sm">
                <p className="font-medium">{x.title}</p>
                <p className="text-muted">{x.body}</p>
              </li>
            ))}
          </ul>
        </Card>
      )}
    </>
  );
}
