/**
 * The coach: a weekly plan and insights from everything you log. Pure and
 * unit tested. Works on its own from your numbers (rulesPlan); when AI is set
 * up, coachFacts is what the AI reads to write a more personal version.
 * Journal text is never part of it.
 */
import { addDays, type ISODate } from "./dates";
import { weekday } from "./habits";
import { formatDuration } from "./sleep";
import { STRENGTH_LABEL, type Finding } from "./patterns";
import { linkSize, varInfo, type Link } from "./correlations";
import { PILLARS, pillarDetail, pillarInfo, rankPillars, scoreSummary, type LifeInput, type Pillar, type WeekScore } from "./life-score";

export interface CoachInsight {
  title: string;
  body: string;
}
export interface CoachStep {
  /** "Every day", "Mon, Wed, Fri", "Sunday evening". */
  when: string;
  area: string;
  action: string;
  why: string;
}
export interface CoachPlan {
  summary: string;
  /** The one thing to focus on this week. */
  focus: string;
  insights: CoachInsight[];
  plan: CoachStep[];
}

export const MAX_INSIGHTS = 5;
export const MAX_STEPS = 7;

/** The week a plan is for: this Monday, or next Monday when it's Sunday (planning ahead). */
export function planWeek(today: ISODate): ISODate {
  const wd = weekday(today);
  return wd === 0 ? addDays(today, 1) : addDays(today, 1 - wd);
}

export interface CoachContext {
  today: ISODate;
  weeks: WeekScore[];
  findings: Finding[];
  links: Link[];
  goals: LifeInput["goals"];
  deepGoal: number;
  money: (n: number) => string;
  habits: { name: string; rate30: number | null; streak: number }[];
  /** Your goals (OKRs) still active, with progress 0-100 and pace. */
  lifeGoals?: { title: string; progress: number | null; pace: string | null }[];
  budgets?: { category: string | null; usedPct: number; pacePct: number; level: string }[];
  /** The weekly review's plain-language changes. */
  reviewFacts?: string;
}

const LOW = 70;

/** Concrete steps for an area that's behind. */
function stepFor(p: Pillar, w: WeekScore, c: CoachContext): CoachStep | null {
  const f = w.facts;
  const why = (s: string) => `${pillarInfo(p).label} scored ${w.pillars[p]} this week. ${s}`;
  switch (p) {
    case "sleep": {
      const short = f.sleepMin !== null ? c.goals.sleep_min - f.sleepMin : 0;
      return {
        when: "Sun to Thu nights",
        area: "Sleep",
        action: short > 20 ? `Start winding down 30 minutes earlier, screens off, aiming for ${formatDuration(c.goals.sleep_min)}` : "Keep the same bedtime and wake time every day, weekends too",
        why: why(f.sleepMin !== null ? `You averaged ${formatDuration(f.sleepMin)} a night.` : "Consistent sleep helps everything else."),
      };
    }
    case "mind":
      return {
        when: "Every day",
        area: "Mind",
        action: "Take a 10-minute walk or do slow breathing when stress climbs, and name one good thing at your check-in",
        why: why(f.mood !== null ? `Your mood averaged ${f.mood} out of 5.` : "Check-ins were thin."),
      };
    case "body":
      return {
        when: "Every day",
        area: "Body",
        action:
          f.steps !== null && f.steps < c.goals.steps
            ? `Walk 15 minutes after lunch to close the gap to ${c.goals.steps.toLocaleString("en-IN")} steps`
            : "Keep a filled water bottle where you work and fit in two short workouts",
        why: why(f.steps !== null ? `You averaged ${f.steps.toLocaleString("en-IN")} steps.` : "Movement and water were low."),
      };
    case "habits": {
      const weak = [...c.habits].filter((h) => h.rate30 !== null).sort((a, b) => (a.rate30 ?? 0) - (b.rate30 ?? 0))[0];
      return {
        when: "Every morning",
        area: "Habits",
        action: weak ? `Make “${weak.name}” tiny (two minutes counts) and do it right after something you already do` : "Do your easiest habit first thing, before checking your phone",
        why: why(weak ? `“${weak.name}” is at ${weak.rate30}% over 30 days.` : `You did ${f.habitRate ?? 0}% of your habits.`),
      };
    }
    case "focus":
      return {
        when: "Mon, Wed, Fri mornings",
        area: "Focus",
        action: `Block ${formatDuration(c.deepGoal)} of deep work with your phone in another room, and start a focus timer`,
        why: why(f.deepMin !== null ? `You logged ${formatDuration(f.deepMin)} of deep work.` : "Top tasks slipped."),
      };
    case "money": {
      const cap = f.allowance ? c.money(Math.round(f.allowance / 7)) : null;
      return {
        when: "Every evening",
        area: "Money",
        action: cap ? `Keep each day under about ${cap} and check what you spent before bed` : "Log every spend and look at the week's total on Sunday",
        why: why(f.spent !== null && f.allowance ? `You spent ${c.money(f.spent)} against a usual ${c.money(f.allowance)}.` : "Spending ran high."),
      };
    }
  }
}

function insightFromFinding(f: Finding): CoachInsight {
  return { title: STRENGTH_LABEL[f.strength], body: f.text };
}

function insightFromLink(l: Link): CoachInsight {
  const size = linkSize(l.r);
  return { title: `${varInfo(l.x).label} and ${varInfo(l.y).label.toLowerCase()}`, body: `${l.text} A ${size} link over ${l.n} days.` };
}

/** Insights in plain words: surest patterns and links first, no repeats. */
export function coachInsights(findings: Finding[], links: Link[]): CoachInsight[] {
  const sure = findings.filter((f) => f.strength !== "hint").map(insightFromFinding);
  const strongLinks = links.filter((l) => l.strength && l.strength !== "hint").map(insightFromLink);
  const out: CoachInsight[] = [];
  // Alternate so both kinds show up.
  for (let i = 0; out.length < MAX_INSIGHTS && (i < sure.length || i < strongLinks.length); i++) {
    if (sure[i]) out.push(sure[i]);
    if (strongLinks[i] && out.length < MAX_INSIGHTS) out.push(strongLinks[i]);
  }
  if (out.length < 2) {
    for (const f of findings.filter((x) => x.strength === "hint")) if (out.length < 3) out.push(insightFromFinding(f));
    for (const l of links.filter((x) => x.strength === "hint")) if (out.length < 3) out.push(insightFromLink(l));
  }
  return out;
}

/** The plan without AI: the areas furthest behind, a test from your best pattern, and keeping your strongest area going. */
export function rulesPlan(c: CoachContext): CoachPlan {
  const cur = c.weeks[c.weeks.length - 1];
  const prev = c.weeks.length > 1 ? c.weeks[c.weeks.length - 2] : null;
  const ranked = rankPillars(cur);
  const plan: CoachStep[] = [];
  for (const p of [...ranked].reverse()) {
    if (p.score >= LOW || plan.length >= 3) break;
    const s = stepFor(p.id, cur, c);
    if (s) plan.push(s);
  }
  const test = c.findings.find((f) => f.test && f.good && f.strength !== "hint");
  if (test?.test)
    plan.push({ when: "All week", area: "Experiment", action: `Try: ${test.test.title.toLowerCase()}`, why: `${test.text} Doing it on purpose for a week shows whether it really helps you.` });
  const best = ranked[0];
  if (best && best.score >= LOW)
    plan.push({
      when: "All week",
      area: pillarInfo(best.id).label,
      action: `Keep your ${pillarInfo(best.id).label.toLowerCase()} routine exactly as it is`,
      why: `It's your strongest area at ${best.score}. Protecting what works matters as much as fixing what doesn't.`,
    });
  if (cur.facts.days < 5)
    plan.unshift({ when: "Every evening", area: "Check-in", action: "Do the one-minute check-in, even on busy days", why: `You checked in on ${cur.facts.days} of 7 days. The coach gets sharper the more it knows.` });
  plan.push({ when: "Sunday evening", area: "Review", action: "Open your weekly review and pick next week's one focus", why: "A five-minute look back keeps the plan honest." });

  const weakest = ranked[ranked.length - 1];
  const focus =
    plan[0]?.area === "Check-in"
      ? "Check in every day this week."
      : weakest && weakest.score < LOW
        ? `${pillarInfo(weakest.id).label}: ${plan.find((p) => p.area === pillarInfo(weakest.id).label)?.action ?? "give it a little more attention"}.`
        : "Keep your routines steady; you're in a good place.";
  return { summary: scoreSummary(cur, prev), focus, insights: coachInsights(c.findings, c.links), plan: plan.slice(0, MAX_STEPS) };
}

/** Everything the AI reads, as plain lines of numbers. No journal text, notes or descriptions. */
export function coachFacts(c: CoachContext): string {
  const cur = c.weeks[c.weeks.length - 1];
  const prev = c.weeks.length > 1 ? c.weeks[c.weeks.length - 2] : null;
  const lines: string[] = [];
  lines.push(`Today: ${c.today}. The plan is for the week starting ${planWeek(c.today)}.`);
  lines.push(`Goals: sleep ${formatDuration(c.goals.sleep_min)}, ${c.goals.steps} steps, ${c.goals.water_ml} ml water, ${formatDuration(c.deepGoal)} deep work a day.`);
  lines.push(`Life score this week (0-100): ${cur.score ?? "not enough data"}${prev?.score != null ? `, last week ${prev.score}` : ""}.`);
  lines.push(`Life score, last ${c.weeks.length} weeks oldest first: ${c.weeks.map((w) => w.score ?? "-").join(", ")}.`);
  for (const p of PILLARS) {
    const v = cur.pillars[p.id];
    if (v === null) continue;
    const detail = pillarDetail(p.id, cur, c.goals, c.deepGoal, c.money);
    const before = prev?.pillars[p.id];
    lines.push(`Area ${p.label}: ${v}${before != null ? ` (last week ${before})` : ""}${detail ? `. ${detail}` : ""}.`);
  }
  if (c.reviewFacts) lines.push("This week compared with last:", c.reviewFacts);
  const pats = c.findings.slice(0, 8);
  if (pats.length) lines.push("Patterns found in the last 90 days (days with vs without):", ...pats.map((f) => `- ${f.text} [${STRENGTH_LABEL[f.strength]}]`));
  const links = c.links.filter((l) => l.strength).slice(0, 8);
  if (links.length) lines.push("Correlations in the last 90 days (Spearman):", ...links.map((l) => `- ${l.text} [r=${l.r.toFixed(2)}, ${l.n} days, ${l.strength}]`));
  if (c.habits.length) lines.push("Habits (30-day completion, current streak):", ...c.habits.slice(0, 12).map((h) => `- ${h.name}: ${h.rate30 ?? "-"}%, ${h.streak}-day streak`));
  if (c.lifeGoals?.length) lines.push("Active goals:", ...c.lifeGoals.slice(0, 8).map((g) => `- ${g.title}: ${g.progress ?? "-"}% done${g.pace ? `, ${g.pace.replace("_", " ")}` : ""}`));
  if (c.budgets?.length)
    lines.push("Budgets this month:", ...c.budgets.slice(0, 8).map((b) => `- ${b.category ?? "All spending"}: ${b.usedPct}% used, ${b.pacePct}% of the month gone (${b.level})`));
  return lines.join("\n");
}

/** Trims an AI answer to the shape the page shows. */
export function cleanPlan(p: CoachPlan): CoachPlan | null {
  const t = (s: unknown, n: number) => (typeof s === "string" ? s.trim().slice(0, n) : "");
  const insights = (p.insights ?? []).map((i) => ({ title: t(i.title, 80), body: t(i.body, 400) })).filter((i) => i.body).slice(0, MAX_INSIGHTS);
  const plan = (p.plan ?? [])
    .map((s) => ({ when: t(s.when, 40), area: t(s.area, 30), action: t(s.action, 240), why: t(s.why, 300) }))
    .filter((s) => s.action)
    .slice(0, MAX_STEPS);
  const summary = t(p.summary, 600);
  if (!summary || !plan.length) return null;
  return { summary, focus: t(p.focus, 240), insights, plan };
}
