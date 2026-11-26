/** Trips and possessions: pure helpers, unit tested. */

export interface Trip {
  id: string;
  name: string;
  destination: string | null;
  start_date: string;
  end_date: string;
  budget: string | number | null;
  notes: string | null;
}
export interface PackingItem {
  id: string;
  trip_id: string;
  name: string;
  packed: boolean;
}
export interface Place {
  id: string;
  name: string;
  location: string | null;
  trip_id: string | null;
  visited: boolean;
  visited_on: string | null;
  note: string | null;
}

export type Condition = "new" | "like_new" | "good" | "fair" | "poor";
export const CONDITIONS: { id: Condition; label: string }[] = [
  { id: "new", label: "New" },
  { id: "like_new", label: "Like new" },
  { id: "good", label: "Good" },
  { id: "fair", label: "Fair" },
  { id: "poor", label: "Poor" },
];
export interface Possession {
  id: string;
  name: string;
  collection: string | null;
  purchase_price: string | number | null;
  purchased_on: string | null;
  current_value: string | number | null;
  condition: Condition | null;
  uses: number;
  notes: string | null;
  gone: boolean;
}

/** Things most trips need. Tap to add them all, then remove what you don't. */
export const PACKING_STARTER = ["Phone charger", "Power bank", "ID / passport", "Wallet and cards", "Toothbrush and paste", "Medicines", "Clothes", "Sleepwear", "Toiletries", "Sunglasses", "Water bottle", "Earphones"];

const day = (d: string) => Date.parse(`${d}T00:00:00Z`) / 864e5;

/** Where a trip stands today. */
export function tripPhase(t: Pick<Trip, "start_date" | "end_date">, today: string): { phase: "upcoming" | "now" | "past"; days: number; length: number } {
  const length = day(t.end_date) - day(t.start_date) + 1;
  if (today < t.start_date) return { phase: "upcoming", days: day(t.start_date) - day(today), length };
  if (today > t.end_date) return { phase: "past", days: day(today) - day(t.end_date), length };
  return { phase: "now", days: day(today) - day(t.start_date) + 1, length };
}

/** Spending against the budget, and per day of the trip. */
export function tripSpend(t: Trip, spent: number) {
  const len = day(t.end_date) - day(t.start_date) + 1;
  const budget = t.budget == null ? null : Number(t.budget);
  return { spent, budget, left: budget == null ? null : budget - spent, perDay: spent / len, over: budget != null && spent > budget };
}

/** Cost per use: what you paid divided by times used (null until it's used or with no price). */
export function costPerUse(p: Pick<Possession, "purchase_price" | "uses">): number | null {
  if (p.purchase_price == null || p.uses <= 0) return null;
  return Number(p.purchase_price) / p.uses;
}

/** Group by collection with totals (paid and worth now), biggest value first. Unnamed collections go last as "Other". */
export function collections(items: Possession[]): { name: string; items: Possession[]; paid: number; worth: number }[] {
  // Same collection whatever the capitals ("sneakers" and "Sneakers"); shown as first typed.
  const by = new Map<string, { name: string; list: Possession[] }>();
  for (const p of items) {
    const name = p.collection?.trim() || "";
    const k = name.toLowerCase();
    const g = by.get(k) ?? { name, list: [] };
    g.list.push(p);
    by.set(k, g);
  }
  return [...by.values()]
    .map(({ name, list }) => ({
      name: name || "Other",
      items: list,
      paid: list.reduce((s, p) => s + Number(p.purchase_price ?? 0), 0),
      worth: list.reduce((s, p) => s + Number(p.current_value ?? p.purchase_price ?? 0), 0),
    }))
    .sort((a, b) => (a.name === "Other" ? 1 : b.name === "Other" ? -1 : b.worth - a.worth));
}
