"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { Check, Plus } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { Button, cn } from "@/components/ui";
import { describeDays, EVERY_DAY } from "@/lib/calc/habits";
import { colorOf, TIMES, type HabitTemplate, type HabitColor } from "@/lib/habits/templates";
import { addHabitFromTemplate, endChallenge, startChallenge } from "./actions";
import { confetti } from "./celebrate";
import { toast } from "@/components/toast";

/** One ready-made habit with a one-tap Add. */
export function TemplateRow({ t, color, today, added, currency }: { t: HabitTemplate; color: HabitColor; today: string; added: boolean; currency: string }) {
  const { run, pending } = useMutation();
  const [done, setDone] = useState(added);
  const c = colorOf(color);
  const time = TIMES.find((x) => x.id === t.time);
  return (
    <li className="flex items-start gap-3 rounded-xl border border-border bg-surface/60 p-3">
      <span className={cn("flex size-10 shrink-0 items-center justify-center rounded-full text-xl", c.soft)} aria-hidden>
        {t.emoji}
      </span>
      <div className="min-w-0 flex-1">
        <div className="text-sm font-medium leading-tight">{t.name}</div>
        <div className="mt-1 flex flex-wrap gap-1 text-[11px]">
          {t.kind === "quit" && <span className="rounded-full bg-surface-2 px-2 py-0.5 text-muted">Quit</span>}
          <span className="rounded-full bg-surface-2 px-2 py-0.5 text-muted">{describeDays(t.days ?? EVERY_DAY)}</span>
          {time && t.time !== "any" && (
            <span className="rounded-full bg-surface-2 px-2 py-0.5 text-muted">
              {time.emoji} {time.label}
            </span>
          )}
          {t.goal && (
            <span className={cn("rounded-full px-2 py-0.5", c.soft, c.text)}>
              Goal {t.goal.value.toLocaleString("en-IN")} {t.goal.unit}
            </span>
          )}
          {t.moneyPerDay != null && (
            <span className="rounded-full bg-emerald-500/12 px-2 py-0.5 text-emerald-700 dark:text-emerald-400">
              Saves ~{currency === "INR" ? "₹" : `${currency} `}
              {t.moneyPerDay}/day
            </span>
          )}
        </div>
        <p className="mt-1.5 text-xs text-muted">{t.tip}</p>
      </div>
      {done ? (
        <span className="inline-flex h-9 shrink-0 items-center gap-1 rounded-lg px-2 text-xs font-medium text-good">
          <Check className="size-4" /> Added
        </span>
      ) : (
        <Button
          variant="secondary"
          className="h-9 shrink-0 text-xs"
          disabled={pending}
          aria-label={`Add ${t.name}`}
          onClick={() =>
            run(async () => {
              const r = await addHabitFromTemplate(t.id, today);
              if (r.ok) {
                setDone(true);
                if (r.message) toast(r.message);
              }
              return r;
            })
          }
        >
          <Plus className="size-4" /> Add
        </Button>
      )}
    </li>
  );
}

/** Start a challenge, or see why it needs Pro. */
export function StartChallenge({ slug, today, locked }: { slug: string; today: string; locked: boolean }) {
  const { run, pending } = useMutation();
  const router = useRouter();
  if (locked)
    return (
      <Button onClick={() => router.push("/pro")} className="w-full sm:w-auto">
        Unlock with Pro
      </Button>
    );
  return (
    <Button
      className="w-full sm:w-auto"
      disabled={pending}
      onClick={() =>
        run(async () => {
          const r = await startChallenge(slug, today);
          if (r.ok) {
            confetti();
            if (r.message) toast(r.message);
            router.refresh();
          }
          return r;
        })
      }
    >
      Start the challenge
    </Button>
  );
}

/** Finish (on or after the last day) or stop a running challenge. */
export function EndChallenge({ id, today, finished }: { id: string; today: string; finished: boolean }) {
  const { run, pending } = useMutation();
  const router = useRouter();
  const [ask, setAsk] = useState(finished);
  const end = (archive: boolean) =>
    run(async () => {
      const r = await endChallenge(id, finished ? "done" : "left", archive, today);
      if (r.ok) {
        if (finished) confetti(undefined, undefined, 50);
        if (r.message) toast(r.message);
        router.refresh();
      }
      return r;
    });
  if (!ask)
    return (
      <button type="button" className="text-xs text-muted underline" onClick={() => setAsk(true)}>
        Stop this challenge
      </button>
    );
  return (
    <div className="space-y-2 rounded-xl bg-surface-2 p-3">
      <p className="text-sm">{finished ? "You made it to the end! Keep these habits going?" : "Stop the challenge? Habits that haven't started yet are removed."}</p>
      <div className="flex flex-wrap gap-2">
        <Button disabled={pending} onClick={() => end(false)}>
          Keep the habits
        </Button>
        <Button variant="secondary" disabled={pending} onClick={() => end(true)}>
          Archive them
        </Button>
        {!finished && (
          <Button variant="ghost" onClick={() => setAsk(false)}>
            Cancel
          </Button>
        )}
      </div>
    </div>
  );
}
