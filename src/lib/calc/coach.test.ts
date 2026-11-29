import { describe, expect, it } from "vitest";
import { addDays, dateRange } from "./dates";
import { buildFactors, buildRows, findPatterns, spendFactor, stressFactor, type PatternEntry, type PatternTx } from "./patterns";
import { findLinks, linkMatrix, linkText, notableLinks, ranks, spearman } from "./correlations";
import { bodyDay, lifeScores, mindDay, moneyScore, scoreSummary, sleepDay, weekScore, weeklyAllowance } from "./life-score";
import { cleanPlan, coachFacts, planWeek, rulesPlan, type CoachContext } from "./coach";

const money = (n: number) => `₹${Math.round(n)}`;
const today = "2026-11-25";
const dates = dateRange(addDays(today, -89), today);
const goals = { steps: 8000, sleep_min: 480, water_ml: 2500 };

// Every third day is a big-spending day; the night after, sleep is ~50 minutes shorter and mood the next day dips.
const big = new Set(dates.filter((_, i) => i % 3 === 0));
const entries: PatternEntry[] = dates.map((d, i) => {
  const after = big.has(addDays(d, -1));
  return {
    entry_date: d,
    mood: after ? 3 : 4,
    energy: 3 + (i % 2),
    stress: i % 5 === 0 ? 4 : 2,
    bedtime: after ? "23:50" : "23:00",
    wake_time: i % 4 ? "07:00" : "06:50",
    sleep_quality: null,
    water_ml: 2000 + (i % 3) * 100,
    steps: 5000 + ((i * 37) % 7) * 500,
  };
});
const txs: PatternTx[] = dates.map((d, i) => ({ occurred_on: d, amount: big.has(d) ? 2500 + (i % 4) * 50 : 300 + (i % 5) * 20, type: "expense" }));
const rows = buildRows(dateRange(dates[0], addDays(today, 1)), entries, txs);

describe("correlations", () => {
  it("ranks ties together", () => {
    expect(ranks([10, 20, 20, 5])).toEqual([2, 3.5, 3.5, 1]);
  });

  it("measures rank correlation with a p-value", () => {
    const a = Array.from({ length: 20 }, (_, i) => i);
    expect(spearman(a, a.map((x) => x * x))!.r).toBeCloseTo(1);
    expect(spearman(a, a.map((x) => -x))!.r).toBeCloseTo(-1);
    expect(spearman(a.slice(0, 10), a.slice(0, 10))).toBeNull();
    const noisy = spearman(a, a.map((x) => (x * 7) % 5));
    expect(noisy!.p).toBeGreaterThan(0.05);
  });

  it("finds that you sleep less after spending days", () => {
    const links = findLinks({ dates, rows });
    const sleep = links.find((l) => l.id === "spend>sleep")!;
    expect(sleep.r).toBeLessThan(-0.5);
    expect(sleep.strength).toBe("strong");
    expect(sleep.text).toBe("You sleep less on nights after you spend more.");
    expect(sleep.good).toBe(false);
    // Sleep the night before the day lines up with that day's mood.
    expect(links.find((l) => l.id === "sleep>mood")!.text).toBe("Your mood is higher after longer nights.");
    // Sleep and sleep quality are never paired, and day-time pairs appear once.
    expect(links.some((l) => l.id === "mood>spend")).toBe(false);
    expect(links.some((l) => l.id === "spend>mood")).toBe(true);
    expect(notableLinks(links)[0].strength).toBe("strong");
  });

  it("builds a grid with one cell per pair", () => {
    const m = linkMatrix(findLinks({ dates, rows }));
    expect(m.vars).toContain("spend");
    expect(m.cell("spend", "sleep")).toBe(m.cell("sleep", "spend"));
    expect(m.cell("mood", "mood")).toBeNull();
  });

  it("reads in plain words", () => {
    expect(linkText("steps", "mood", 0.4)).toBe("Your mood is higher on days you walk more.");
    expect(linkText("stress", "sleep_quality", -0.4)).toBe("Your sleep is worse on nights after more stressful days.");
  });
});

describe("new pattern factors", () => {
  it("flags big-spending days and finds shorter sleep after them", () => {
    const f = spendFactor(rows, dates, today, money)!;
    expect(f.day).toMatch(/^on days you spend ₹25\d\d\+$/);
    expect(f.on(dates[0])).toBe(true);
    expect(f.on(dates[1])).toBe(false);
    const factors = buildFactors({ dates, rows, today, habits: [], habitLogs: [], workouts: [], goals, extra: [f, stressFactor(rows, today)] });
    const found = findPatterns(dates, rows, factors, money);
    const sleep = found.find((x) => x.id === "big-spend|sleep")!;
    expect(sleep.text).toMatch(/^You sleep 50 min less on nights after you spend ₹25\d\d\+/);
    expect(found.some((x) => x.id === "big-spend|spend")).toBe(false);
  });

  it("needs some spending to flag", () => {
    expect(spendFactor(buildRows(dates, [], []), dates, today, money)).toBeNull();
  });
});

describe("life score", () => {
  it("scores each area 0 to 1", () => {
    expect(mindDay(5, 5, 1)).toBe(1);
    expect(mindDay(1, null, 5)).toBe(0);
    expect(mindDay(null, null, null)).toBeNull();
    expect(sleepDay(480, null, 480)).toBe(1);
    expect(sleepDay(240, null, 480)).toBe(0);
    expect(sleepDay(360, null, 480)).toBe(0.5);
    expect(sleepDay(480, 1, 480)).toBeCloseTo(0.7);
    expect(sleepDay(480 + 120 + 240, null, 480)).toBe(0);
    expect(bodyDay(4000, null, false, goals)).toBe(0.5);
    expect(bodyDay(4000, null, true, goals)).toBeCloseTo(0.7);
    expect(bodyDay(null, null, true, goals)).toBe(1);
    expect(moneyScore(900, 1000)).toBe(1);
    expect(moneyScore(1500, 1000)).toBe(0.5);
    expect(moneyScore(2500, 1000)).toBe(0);
  });

  it("averages only the areas you track", () => {
    const w = weekScore(addDays(today, -6), today, { rows, goals }, null);
    expect(w.pillars.habits).toBeNull();
    expect(w.pillars.focus).toBeNull();
    expect(w.pillars.money).toBeNull();
    expect(w.pillars.mind).not.toBeNull();
    const have = [w.pillars.mind, w.pillars.sleep, w.pillars.body] as number[];
    expect(w.score).toBe(Math.round(have.reduce((a, b) => a + b) / 3));
  });

  it("needs two areas for a score", () => {
    const only = buildRows(dateRange(addDays(today, -6), today), [], txs);
    expect(weekScore(addDays(today, -6), today, { rows: only, goals }, 5000).score).toBeNull();
  });

  it("judges money by your budget, or your usual week", () => {
    expect(weeklyAllowance({ rows, goals, monthlyBudget: 30440 }, [])).toBeCloseTo(7000);
    const weeks = lifeScores({ rows, goals }, today, 12);
    expect(weeks).toHaveLength(12);
    expect(weeks[11].end).toBe(today);
    expect(weeks[11].facts.allowance).toBeGreaterThan(0);
    expect(weeks[11].pillars.money).not.toBeNull();
  });

  it("explains itself", () => {
    const [prev, cur] = lifeScores({ rows, goals, habitScores: new Map(dates.map((d) => [d, 0.2])) }, today, 2);
    expect(scoreSummary(cur, prev)).toMatch(/^Your life score is \d+ this week, (about the same as last week|(up|down) \d+ on last week)\. .+ is going best; habits needs the most attention\.$/);
    expect(scoreSummary({ ...cur, score: null }, null)).toMatch(/^Log a few days/);
  });
});

describe("coach", () => {
  const habitScores = new Map(dates.map((d) => [d, 0.3]));
  const weeks = lifeScores({ rows, goals, habitScores }, today, 12);
  const links = findLinks({ dates, rows, habits: habitScores });
  const factors = buildFactors({ dates, rows, today, habits: [], habitLogs: [], workouts: [], goals, extra: [spendFactor(rows, dates, today, money)!] });
  const ctx: CoachContext = {
    today,
    weeks,
    findings: findPatterns(dates, rows, factors, money),
    links,
    goals,
    deepGoal: 120,
    money,
    habits: [
      { name: "Read", rate30: 20, streak: 0 },
      { name: "Stretch", rate30: 60, streak: 3 },
    ],
    budgets: [{ category: null, usedPct: 70, pacePct: 80, level: "ok" }],
  };

  it("plans the week ahead on Sundays", () => {
    expect(planWeek("2026-11-25")).toBe("2026-11-23"); // Wednesday → this Monday
    expect(planWeek("2026-11-29")).toBe("2026-11-30"); // Sunday → next Monday
    expect(planWeek("2026-11-30")).toBe("2026-11-30");
  });

  it("writes a plan from the numbers alone", () => {
    const p = rulesPlan(ctx);
    expect(p.summary).toMatch(/^Your life score is \d+/);
    expect(p.plan.find((s) => s.area === "Habits")!.action).toContain("“Read”");
    expect(p.plan.at(-1)!.area).toBe("Review");
    expect(p.plan.length).toBeLessThanOrEqual(7);
    expect(p.insights.length).toBeGreaterThan(0);
    expect(p.insights.some((i) => /spend/.test(i.body))).toBe(true);
    expect(p.focus).toMatch(/^Habits: /);
  });

  it("gives the AI numbers, not words from the journal", () => {
    const facts = coachFacts(ctx);
    expect(facts).toContain("Life score this week");
    expect(facts).toContain("Area Habits: 30");
    expect(facts).toContain("You sleep less on nights after you spend more.");
    expect(facts).toContain("- Read: 20%, 0-day streak");
    expect(facts).toContain("All spending: 70% used");
  });

  it("trims what the AI sends back", () => {
    expect(cleanPlan({ summary: "", focus: "", insights: [], plan: [] })).toBeNull();
    const long = "x".repeat(1000);
    const p = cleanPlan({ summary: "Hi", focus: long, insights: Array(9).fill({ title: "t", body: "b" }), plan: Array(9).fill({ when: "Mon", area: "Sleep", action: "a", why: "w" }) })!;
    expect(p.insights).toHaveLength(5);
    expect(p.plan).toHaveLength(7);
    expect(p.focus).toHaveLength(240);
  });
});
