/**
 * Areas of the app you can switch off in Settings. A switched-off module
 * leaves the menus, search and Today; its data stays and comes back when
 * it's switched on again. Today, Tasks, History, Settings and More are
 * always on.
 */

export type ModuleId =
  | "money"
  | "health"
  | "food"
  | "habits"
  | "focus"
  | "study"
  | "notes"
  | "projects"
  | "goals"
  | "learn"
  | "media"
  | "travel"
  | "stuff"
  | "trackers"
  | "journal"
  | "family"
  | "life"
  | "insights";

export const MODULES: { id: ModuleId; label: string; blurb: string; hrefs: string[] }[] = [
  { id: "habits", label: "Habits", blurb: "Habits, challenges and the habit sheet", hrefs: ["/habits"] },
  { id: "money", label: "Money", blurb: "Spending, budgets, bills, savings and net worth", hrefs: ["/money"] },
  { id: "health", label: "Health and fitness", blurb: "Water, steps, sleep, weight, workouts, connected apps", hrefs: ["/health", "/connections"] },
  { id: "food", label: "Food", blurb: "Meals, caffeine, fasting, groceries, weight goal", hrefs: ["/food"] },
  { id: "projects", label: "Projects", blurb: "Projects with tasks and subtasks", hrefs: ["/projects"] },
  { id: "focus", label: "Focus and time", blurb: "Focus timer, deep work and time log", hrefs: ["/focus", "/timelog"] },
  { id: "goals", label: "Goals", blurb: "Goals and key results", hrefs: ["/goals"] },
  { id: "notes", label: "Notes", blurb: "Notes with [[links]]", hrefs: ["/notes"] },
  { id: "journal", label: "Journal", blurb: "Wins, gratitude and reflections", hrefs: ["/journal"] },
  { id: "study", label: "Study", blurb: "Exam prep and study sessions", hrefs: ["/study"] },
  { id: "learn", label: "Learn", blurb: "Books, courses and skills", hrefs: ["/learn"] },
  { id: "media", label: "Watchlist", blurb: "Movies, shows, games, podcasts", hrefs: ["/media"] },
  { id: "trackers", label: "Trackers", blurb: "Your own daily trackers", hrefs: ["/trackers"] },
  { id: "life", label: "Life admin", blurb: "Renewals, documents and people", hrefs: ["/life"] },
  { id: "travel", label: "Travel", blurb: "Trips, packing and places", hrefs: ["/travel"] },
  { id: "stuff", label: "Things", blurb: "What you own and cost per use", hrefs: ["/stuff"] },
  { id: "family", label: "Family", blurb: "Shared lists with your household", hrefs: ["/family"] },
  { id: "insights", label: "Insights and reviews", blurb: "Insights, coach, reports, Wrapped and sharing", hrefs: ["/insights", "/coach", "/report", "/share", "/wrapped", "/review", "/experiments"] },
];

const IDS = new Set<string>(MODULES.map((m) => m.id));
export const isModuleId = (s: string): s is ModuleId => IDS.has(s);

/** The module a page belongs to, if it can be switched off. */
export function moduleOf(href: string): ModuleId | null {
  for (const m of MODULES) if (m.hrefs.some((h) => href === h || href.startsWith(`${h}/`))) return m.id;
  return null;
}

/** Keeps the pages whose module is on. */
export function visibleHrefs<T extends { href: string }>(items: T[], hidden: readonly string[]): T[] {
  if (!hidden.length) return items;
  const off = new Set(hidden);
  return items.filter((i) => {
    const m = moduleOf(i.href);
    return !m || !off.has(m);
  });
}

/** Cleans a list from a form or the database: known ids only, no repeats. */
export function cleanHidden(list: unknown): ModuleId[] {
  if (!Array.isArray(list)) return [];
  return [...new Set(list.filter((x): x is string => typeof x === "string").filter(isModuleId))];
}
