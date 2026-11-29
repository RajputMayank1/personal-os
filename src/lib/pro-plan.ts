/**
 * What Pro costs and what it unlocks. Change prices here and in the Razorpay
 * plans together (Razorpay charges what its plan says; this is what we show).
 */
export const PRO_PRICES = { month: 99, year: 799 } as const;
export type ProPlan = keyof typeof PRO_PRICES;

export const TRIAL_DAYS = 7;
/** Custom trackers on the free plan. Pro allows up to 20. */
export const FREE_TRACKERS = 2;

export const PRO_FEATURES = [
  { title: "AI coach and life score", body: "A weekly plan and insights from all your logs, one score for your week, and how mood, sleep, money and habits move together" },
  { title: "AI help everywhere", body: "Quick log reads anything you type, food photo estimates, and a written weekly review" },
  { title: "Patterns", body: "What really moves your mood, sleep and spending, found in your own data" },
  { title: "Experiments", body: "Test a change for 7 to 30 days and see whether it worked" },
  { title: "Monthly report", body: "Your month across every area, compared with the last, printable as a PDF" },
  { title: "Unlimited trackers", body: `Up to 20 custom trackers (free has ${FREE_TRACKERS})` },
  { title: "Year Wrapped", body: "Your whole year as a story of beautiful cards: top habits, workouts, deep work, reading, mood and more, ready to share" },
  { title: "Family", body: "Start a household with a shared grocery list and to-dos. People you invite join free" },
  { title: "Connected apps", body: "Strava and Fitbit workouts, steps, sleep and weight, synced automatically" },
] as const;

export type ProFeature = "coach" | "ai" | "patterns" | "experiments" | "report" | "trackers" | "family" | "wrapped" | "connections";

export const PRO_PITCH: Record<ProFeature, string> = {
  coach: "The coach and life score are part of Pro.",
  ai: "AI help is part of Pro.",
  patterns: "Patterns are part of Pro.",
  experiments: "Experiments are part of Pro.",
  report: "The monthly report is part of Pro.",
  trackers: `The free plan includes ${FREE_TRACKERS} custom trackers. Pro gives you up to 20.`,
  wrapped: "Year Wrapped is part of Pro.",
  family: "Starting a household is part of Pro. Joining one with an invite code is free.",
  connections: "Connecting Strava and Fitbit is part of Pro.",
};
