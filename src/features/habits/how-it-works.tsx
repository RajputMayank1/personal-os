import { Check, Flame, Pause, Snowflake } from "lucide-react";

const STEPS = [
  { icon: <Check className="size-4" />, title: "Tick it off", body: "Each habit shows on Today on the days it's due. One tap marks it done.", tone: "bg-emerald-500/15 text-emerald-600" },
  { icon: <Flame className="size-4" />, title: "Grow a streak", body: "Every due day in a row adds to your streak. Days it isn't due don't count against you.", tone: "bg-orange-500/15 text-orange-600" },
  { icon: <Snowflake className="size-4" />, title: "Missed one? Freeze it", body: "A freeze covers a missed day so your streak lives on. You get a few each month.", tone: "bg-sky-500/15 text-sky-600" },
  { icon: <Pause className="size-4" />, title: "Sick or away? Pause", body: "Pause a habit for a few days and your streak waits for you.", tone: "bg-violet-500/15 text-violet-600" },
];

/** A short guide for someone new to habit tracking. */
export function HowHabitsWork() {
  return (
    <section className="glass rounded-2xl border p-4">
      <h2 className="mb-3 text-sm font-semibold">How habits work here</h2>
      <ol className="grid gap-3 sm:grid-cols-2">
        {STEPS.map((s, i) => (
          <li key={s.title} className="flex gap-3">
            <span className={`flex size-8 shrink-0 items-center justify-center rounded-full ${s.tone}`}>{s.icon}</span>
            <div>
              <div className="text-sm font-medium">
                {i + 1}. {s.title}
              </div>
              <p className="text-xs text-muted">{s.body}</p>
            </div>
          </li>
        ))}
      </ol>
      <p className="mt-3 text-xs text-muted">Start with one or two easy ones. Small and daily beats big and rare.</p>
    </section>
  );
}
