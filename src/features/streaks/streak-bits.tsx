"use client";

import { useState } from "react";
import Link from "next/link";
import { Snowflake } from "lucide-react";
import { Button } from "@/components/ui";
import { useMutation, withToast } from "@/components/use-mutation";
import { formatShortDate } from "@/lib/calc/dates";
import type { CheckinStreak } from "@/lib/calc/streaks";
import { freezeCheckin, setAutoFreeze } from "./actions";

/** "Streak protection saved…", after missed days were frozen by themselves. */
export function StreakSaved({ saved }: { saved: { checkin: number | null; habits: string[] } }) {
  const parts = [saved.checkin && `your ${saved.checkin}-day check-in streak`, saved.habits.length === 1 ? `your “${saved.habits[0]}” streak` : saved.habits.length > 1 && `${saved.habits.length} habit streaks`].filter(Boolean);
  if (!parts.length) return null;
  return (
    <p className="flex items-center gap-2 rounded-2xl border border-sky-500/30 bg-sky-500/10 px-4 py-2.5 text-sm">
      <Snowflake className="size-4 shrink-0 text-sky-500" />
      <span>
        Streak protection used a freeze for a missed day and kept {parts.join(" and ")}.{" "}
        <Link href="/settings#streaks" className="text-accent">
          Settings
        </Link>
      </span>
    </p>
  );
}

/** Missed yesterday's check-in: one tap keeps the streak. */
export function CheckinFreeze({ s, pro }: { s: CheckinStreak; pro: boolean }) {
  const { run, pending } = useMutation();
  const [hidden, setHidden] = useState(false);
  if (!s.freezable || hidden) return null;
  return (
    <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-sky-500/30 bg-sky-500/10 px-4 py-2.5 text-sm">
      <Snowflake className="size-4 shrink-0 text-sky-500" />
      <span className="min-w-0 flex-1">
        No check-in on {formatShortDate(s.freezable)}. A freeze keeps your <b>{s.saves}-day</b> streak ({s.left} left this month{!pro && s.left <= 1 ? ", Pro has more" : ""}).
      </span>
      <Button
        variant="secondary"
        className="h-8 text-xs"
        disabled={pending}
        onClick={() =>
          run(withToast(() => freezeCheckin(s.freezable!)), () => setHidden(true), { undo: () => setHidden(false) })
        }
      >
        Use a freeze
      </Button>
    </div>
  );
}

/** Settings: streak protection on or off. */
export function AutoFreezeToggle({ on: initial, pro, habitFreezes, checkinFreezes }: { on: boolean; pro: boolean; habitFreezes: number; checkinFreezes: number }) {
  const { run } = useMutation();
  const [on, setOn] = useState(initial);
  return (
    <div className="space-y-2 text-sm">
      <p className="text-muted">
        Missed a day? A freeze keeps the streak going. You get {habitFreezes} a month for each habit and {checkinFreezes} for your daily check-in{pro ? "" : "; Pro has more"}.
      </p>
      {pro ? (
        <label className="flex items-start gap-2">
          <input
            type="checkbox"
            checked={on}
            onChange={(e) => {
              const v = e.target.checked;
              setOn(v);
              run(withToast(() => setAutoFreeze(v)), undefined, { undo: () => setOn(!v) });
            }}
            className="mt-0.5 size-4 accent-[var(--color-accent)]"
          />
          <span>
            <b>Streak protection.</b> When you miss a day, use a freeze for it automatically (only when it saves a streak, and never for a day you marked as skipped).
          </span>
        </label>
      ) : (
        <p>
          <Link href="/pro" className="text-accent">
            Streak protection
          </Link>{" "}
          uses a freeze for a missed day by itself, so you never lose a streak by forgetting. Part of Pro.
        </p>
      )}
    </div>
  );
}
