import Link from "next/link";
import { notFound } from "next/navigation";
import { ArrowLeft, CheckCircle2, Flame, PiggyBank, Target, Trophy } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getChallenges, getHabits } from "@/lib/habits-data";
import { addDays, localToday } from "@/lib/calc/dates";
import { describeDays, habitStats, habitTotals, nextMonthOf, type HabitLog } from "@/lib/calc/habits";
import { colorOf, findChallenge, TIMES } from "@/lib/habits/templates";
import { getStreakPlan } from "@/lib/streaks-data";
import { Card, cn } from "@/components/ui";
import { MonthCalendar } from "@/features/habits/month-calendar";
import { formatMoney } from "@/lib/calc/finance";

const fmtMoney0 = (n: number, c: string) => formatMoney(Math.round(n), c);

export const metadata = { title: "Habit · Personal OS" };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default async function HabitPage({ params, searchParams }: { params: Promise<{ id: string }>; searchParams: Promise<{ m?: string }> }) {
  const [{ id }, { m }] = await Promise.all([params, searchParams]);
  if (!UUID.test(id)) notFound();
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const [{ habits }, plan, runs] = await Promise.all([getHabits(supabase, user.id, addDays(today, -1)), getStreakPlan(supabase, user), getChallenges(supabase, user.id)]);
  const h = habits.find((x) => x.id === id);
  if (!h) notFound();
  const { data } = await supabase.from("habit_logs").select("habit_id,log_date,status,reason").eq("habit_id", h.id).eq("user_id", user.id).order("log_date");
  const logs = (data ?? []) as HabitLog[];
  const month = m && /^\d{4}-(0[1-9]|1[0-2])$/.test(m) && m <= today.slice(0, 7) ? m : today.slice(0, 7);

  const s = habitStats(h, logs, today, plan.habitFreezes);
  const all = habitTotals(h, logs, h.start_date, today, today);
  const inMonth = habitTotals(h, logs, `${month}-01`, addDays(`${nextMonthOf(month)}-01`, -1), today);
  const c = colorOf(h.color);
  const time = TIMES.find((t) => t.id === (h.time_of_day ?? "any"));
  const run = h.challenge_id ? runs.find((r) => r.id === h.challenge_id) : null;
  const challenge = run ? findChallenge(run.slug) : null;
  const saved = h.money_per_day ? h.money_per_day * all.done : 0;
  const monthName = new Date(`${month}-01T00:00:00Z`).toLocaleDateString("en-IN", { month: "long", timeZone: "UTC" });

  const tiles = [
    { icon: <Flame className="size-5 text-orange-500" />, label: "Current streak", value: s.streak, tone: "bg-orange-500/10" },
    { icon: <CheckCircle2 className="size-5 text-emerald-500" />, label: h.kind === "quit" ? "Clean days" : "Times done", value: all.done, tone: "bg-emerald-500/10" },
    { icon: <Target className="size-5 text-rose-500" />, label: `${monthName} rate`, value: inMonth.rate == null ? "–" : `${inMonth.rate}%`, tone: "bg-rose-500/10" },
  ];

  return (
    <div className="space-y-5">
      <Link href="/habits" className="inline-flex items-center gap-1 text-sm text-muted hover:text-text">
        <ArrowLeft className="size-4" /> Habits
      </Link>
      <header className="flex items-center gap-3">
        <span className={cn("flex size-14 items-center justify-center rounded-2xl text-3xl", c.soft)} aria-hidden>
          {h.emoji || (h.kind === "quit" ? "🚫" : "✨")}
        </span>
        <div>
          <h1 className="text-2xl font-bold tracking-tight">{h.name}</h1>
          <p className="text-sm text-muted">
            {h.kind === "quit" ? "Quit · " : ""}
            {describeDays(h.days, h.per_week)}
            {time && h.time_of_day !== "any" ? ` · ${time.label}` : ""}
            {h.goal_value != null ? ` · Goal ${h.goal_value} ${h.goal_unit}` : ""}
          </p>
          {challenge && run?.status === "active" && (
            <Link href={`/habits/challenges/${challenge.slug}`} className={cn("mt-1 inline-block text-xs font-medium", c.text)}>
              Part of {challenge.emoji} {challenge.title}
            </Link>
          )}
        </div>
      </header>

      <div className="grid grid-cols-3 gap-2">
        {tiles.map((t) => (
          <div key={t.label} className={cn("rounded-2xl p-3", t.tone)}>
            {t.icon}
            <div className="mt-1 text-xs text-muted">{t.label}</div>
            <div className="text-2xl font-bold tabular-nums">{t.value}</div>
          </div>
        ))}
      </div>

      <Card>
        <MonthCalendar habit={h} logs={logs} month={month} today={today} />
      </Card>

      <div className={cn("flex items-center gap-3 rounded-2xl p-4", c.soft)}>
        <span className={cn("flex size-12 items-center justify-center rounded-full", c.fill)}>
          <Trophy className="size-6" />
        </span>
        <div>
          {s.streak > 0 ? (
            <>
              <div className="text-xs font-semibold uppercase tracking-wide text-muted">You&apos;re on a</div>
              <div className={cn("text-xl font-extrabold", c.text)}>
                {s.streak} day{s.streak === 1 ? "" : "s"} streak!
              </div>
            </>
          ) : (
            <div className="font-semibold">Tick it off today to start a new streak.</div>
          )}
          <div className="text-xs text-muted">
            Best ever: {s.best} · {all.rate == null ? "nothing due yet" : `${all.rate}% of due days since you started`}
          </div>
        </div>
      </div>

      {h.money_per_day ? (
        <Card className="flex items-center gap-3">
          <PiggyBank className="size-8 text-emerald-500" />
          <div>
            <div className="text-xl font-bold tabular-nums">{fmtMoney0(saved, profile.currency)} saved</div>
            <div className="text-xs text-muted">
              {fmtMoney0(h.money_per_day, profile.currency)} for each of {all.done} day{all.done === 1 ? "" : "s"}. At this pace that&apos;s {fmtMoney0(h.money_per_day * 365 * ((all.rate ?? 100) / 100), profile.currency)} a year.{" "}
              <Link href="/money" className="text-accent">
                Put it towards a savings goal
              </Link>
            </div>
          </div>
        </Card>
      ) : null}
    </div>
  );
}
