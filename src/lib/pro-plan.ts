/**
 * What Pro costs and what it unlocks. Change prices here and in the Razorpay
 * plans together (Razorpay charges what its plan says; this is what we show).
 */
export const PRO_PRICES = { month: 99, year: 799 } as const;
export type ProPlan = keyof typeof PRO_PRICES;

export const TRIAL_DAYS = 7;
/** Custom trackers on the free plan. Pro allows up to 20. */
export const FREE_TRACKERS = 2;
/** Streak freezes a month: per habit, and for the daily check-in streak. */
export const HABIT_FREEZES = { free: 2, pro: 5 } as const;
export const CHECKIN_FREEZES = { free: 1, pro: 3 } as const;
/** AI quick logs (typed or spoken) a day on the free plan, so people see what it does. */
export const FREE_AI_PER_DAY = 3;
/** Charts on the free plan go back this far; Pro adds a one-year view. */
export const FREE_CHART_DAYS = 90;
/** Year Wrapped cards on the free plan. Pro gets every card and no SelfStacker mark. */
export const FREE_WRAPPED_CARDS: readonly string[] = ["intro", "showed-up", "habits", "persona", "summary"];

export const PRO_FEATURES = [
  { title: "AI coach and life score", body: "A weekly plan and insights from all your logs, one score for your week, and how mood, sleep, money and habits move together" },
  { title: "AI help everywhere", body: `Unlimited quick log and voice (free has ${FREE_AI_PER_DAY} a day), food photo estimates, and a written weekly review` },
  { title: "Barcode scanner", body: "Scan a packet and its calories and macros fill in, from Open Food Facts" },
  { title: "Streak protection", body: `${HABIT_FREEZES.pro} freezes a month per habit (free has ${HABIT_FREEZES.free}), check-in streak freezes, and a missed day saved for you automatically` },
  { title: "Patterns", body: "What really moves your mood, sleep and spending, found in your own data" },
  { title: "Experiments", body: "Test a change for 7 to 30 days and see whether it worked" },
  { title: "Monthly report", body: "Your month across every area, compared with the last, printable as a PDF" },
  { title: "Unlimited trackers", body: `Up to 20 custom trackers (free has ${FREE_TRACKERS})` },
  { title: "Full Year Wrapped", body: "Every card of your year (workouts, deep work, reading, mood, sleep, money, your year in pixels) and no SelfStacker mark on them. The main cards are free" },
  { title: "One-year charts", body: `See a whole year of mood, sleep, steps, spending and weight in Insights and Health (free goes back ${FREE_CHART_DAYS} days)` },
  { title: "Family", body: "Start a household with a shared grocery list and to-dos. People you invite join free" },
  { title: "Connected apps", body: "Strava and Fitbit workouts, steps, sleep and weight, synced automatically" },
  { title: "Every guided challenge", body: "Calm mind, confidence, money reset, exam sprint and digital detox, on top of the free sleep, walking and morning plans" },
] as const;

export type ProFeature = "coach" | "ai" | "aiLimit" | "patterns" | "experiments" | "report" | "trackers" | "family" | "wrapped" | "barcode" | "streaks" | "charts" | "connections" | "challenges";

export const PRO_PITCH: Record<ProFeature, string> = {
  coach: "The coach and life score are part of Pro.",
  ai: "AI help is part of Pro.",
  aiLimit: `You've used today's ${FREE_AI_PER_DAY} free AI logs. Pro makes them unlimited, or type it in the usual way.`,
  patterns: "Patterns are part of Pro.",
  experiments: "Experiments are part of Pro.",
  report: "The monthly report is part of Pro.",
  trackers: `The free plan includes ${FREE_TRACKERS} custom trackers. Pro gives you up to 20.`,
  wrapped: "The rest of your Wrapped cards are part of Pro.",
  family: "Starting a household is part of Pro. Joining one with an invite code is free.",
  barcode: "The barcode scanner is part of Pro.",
  streaks: "Streak protection is part of Pro.",
  charts: `Free charts go back ${FREE_CHART_DAYS} days. Pro adds a one-year view.`,
  connections: "Connecting Strava and Fitbit is part of Pro.",
  challenges: "This challenge is part of Pro. Sleep reset, Walk every day and Energising mornings are free.",
};
