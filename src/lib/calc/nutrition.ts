/** Food, drinks and fasting: pure helpers, unit tested. */
import type { Factor } from "./patterns";

export type MealType = "breakfast" | "lunch" | "dinner" | "snack";
export const MEAL_TYPES: { id: MealType; label: string; emoji: string }[] = [
  { id: "breakfast", label: "Breakfast", emoji: "🍳" },
  { id: "lunch", label: "Lunch", emoji: "🍛" },
  { id: "dinner", label: "Dinner", emoji: "🍲" },
  { id: "snack", label: "Snack", emoji: "🍎" },
];

/** A sensible meal for the time of day. */
export function mealForHour(h: number): MealType {
  if (h >= 5 && h < 11) return "breakfast";
  if (h >= 12 && h < 16) return "lunch";
  if (h >= 19 && h < 23) return "dinner";
  return "snack";
}

export interface Meal {
  id: string;
  eaten_on: string;
  meal: MealType;
  description: string;
  calories: number | null;
  protein_g: string | number | null;
  carbs_g: string | number | null;
  fat_g: string | number | null;
  source: "manual" | "ai_photo" | "ai_text" | "barcode";
  /** What the AI saw (or a scanned packet), one food per entry. Null for meals typed in by hand. */
  items?: MealItem[] | null;
}

/** One food in a meal, as the AI estimated it. qty scales the portion (0.5 = half). */
export interface MealItem {
  name: string;
  portion: string;
  grams: number;
  calories: number;
  protein_g: number;
  carbs_g: number;
  fat_g: number;
  qty: number;
}

export const ITEM_QTYS = [0.5, 1, 1.5, 2, 3] as const;

/** Totals for a meal's items at their chosen portions. */
export function itemTotals(items: MealItem[]): { calories: number; protein_g: number; carbs_g: number; fat_g: number } {
  const t = { calories: 0, protein_g: 0, carbs_g: 0, fat_g: 0 };
  for (const i of items) {
    t.calories += i.calories * i.qty;
    t.protein_g += i.protein_g * i.qty;
    t.carbs_g += i.carbs_g * i.qty;
    t.fat_g += i.fat_g * i.qty;
  }
  return { calories: Math.round(t.calories), protein_g: Math.round(t.protein_g * 10) / 10, carbs_g: Math.round(t.carbs_g * 10) / 10, fat_g: Math.round(t.fat_g * 10) / 10 };
}

/** "2 rotis, Dal" from the items, with ×1.5 where a portion was changed. */
export function itemsDescription(items: MealItem[]): string {
  return items.map((i) => (i.qty === 1 ? i.name : `${i.name} ×${i.qty}`)).join(", ").slice(0, 200);
}

export interface Drink {
  id: string;
  drunk_on: string;
  drunk_at: string | null;
  kind: "caffeine" | "alcohol";
  label: string;
  caffeine_mg: number | null;
  alcohol_units: string | number | null;
}

export interface Fast {
  id: string;
  started_at: string;
  ended_at: string | null;
  target_hours: number;
}

export interface FoodGoals {
  calories: number | null;
  protein_g: number | null;
  caffeine_mg: number;
  /** "HH:MM" or null. */
  caffeine_cutoff: string | null;
}

/** Typical caffeine (mg) and standard drinks (10 g alcohol), one tap each. */
export const DRINK_PRESETS: { kind: "caffeine" | "alcohol"; label: string; amount: number; emoji: string }[] = [
  { kind: "caffeine", label: "Coffee", amount: 95, emoji: "☕" },
  { kind: "caffeine", label: "Espresso", amount: 63, emoji: "☕" },
  { kind: "caffeine", label: "Chai", amount: 40, emoji: "🍵" },
  { kind: "caffeine", label: "Green tea", amount: 30, emoji: "🍵" },
  { kind: "caffeine", label: "Cola", amount: 35, emoji: "🥤" },
  { kind: "caffeine", label: "Energy drink", amount: 80, emoji: "⚡" },
  { kind: "alcohol", label: "Beer (330 ml)", amount: 1.3, emoji: "🍺" },
  { kind: "alcohol", label: "Wine (150 ml)", amount: 1.4, emoji: "🍷" },
  { kind: "alcohol", label: "Small peg (30 ml)", amount: 0.9, emoji: "🥃" },
  { kind: "alcohol", label: "Large peg (60 ml)", amount: 1.9, emoji: "🥃" },
];

/** Rough numbers for common foods, so you can log without AI or a label. Per usual serving. */
export const COMMON_FOODS: { name: string; calories: number; protein: number; carbs: number; fat: number }[] = [
  { name: "Roti / chapati", calories: 120, protein: 3, carbs: 18, fat: 3.7 },
  { name: "Rice (1 bowl)", calories: 200, protein: 4, carbs: 45, fat: 0.4 },
  { name: "Dal (1 bowl)", calories: 150, protein: 9, carbs: 20, fat: 4 },
  { name: "Sabzi (1 bowl)", calories: 130, protein: 3, carbs: 12, fat: 8 },
  { name: "Paneer (100 g)", calories: 265, protein: 18, carbs: 3, fat: 20 },
  { name: "Curd (1 bowl)", calories: 100, protein: 6, carbs: 7, fat: 5 },
  { name: "Egg", calories: 78, protein: 6, carbs: 0.6, fat: 5 },
  { name: "Omelette (2 eggs)", calories: 190, protein: 13, carbs: 1, fat: 15 },
  { name: "Chicken curry (1 bowl)", calories: 280, protein: 25, carbs: 8, fat: 16 },
  { name: "Poha (1 plate)", calories: 250, protein: 5, carbs: 45, fat: 6 },
  { name: "Idli (2)", calories: 120, protein: 4, carbs: 24, fat: 0.5 },
  { name: "Dosa", calories: 170, protein: 4, carbs: 28, fat: 5 },
  { name: "Paratha", calories: 260, protein: 5, carbs: 36, fat: 11 },
  { name: "Banana", calories: 105, protein: 1.3, carbs: 27, fat: 0.4 },
  { name: "Apple", calories: 95, protein: 0.5, carbs: 25, fat: 0.3 },
  { name: "Milk (1 glass)", calories: 150, protein: 8, carbs: 12, fat: 8 },
  { name: "Oats (1 bowl)", calories: 150, protein: 5, carbs: 27, fat: 3 },
  { name: "Bread slice", calories: 75, protein: 3, carbs: 13, fat: 1 },
  { name: "Sandwich", calories: 300, protein: 12, carbs: 35, fat: 12 },
  { name: "Biryani (1 plate)", calories: 500, protein: 20, carbs: 60, fat: 18 },
  { name: "Samosa", calories: 260, protein: 4, carbs: 30, fat: 14 },
  { name: "Pizza slice", calories: 285, protein: 12, carbs: 36, fat: 10 },
  { name: "Burger", calories: 450, protein: 22, carbs: 40, fat: 22 },
  { name: "Salad (1 bowl)", calories: 80, protein: 2, carbs: 10, fat: 4 },
  { name: "Protein shake", calories: 150, protein: 25, carbs: 5, fat: 2 },
  { name: "Nuts (handful)", calories: 170, protein: 5, carbs: 6, fat: 15 },
  { name: "Phulka (no ghee)", calories: 75, protein: 2.5, carbs: 15, fat: 0.5 },
  { name: "Rajma (1 bowl)", calories: 210, protein: 11, carbs: 28, fat: 6 },
  { name: "Chole (1 bowl)", calories: 240, protein: 10, carbs: 30, fat: 9 },
  { name: "Upma (1 plate)", calories: 230, protein: 5, carbs: 35, fat: 8 },
  { name: "Masala dosa", calories: 380, protein: 7, carbs: 50, fat: 16 },
  { name: "Sambar (1 bowl)", calories: 130, protein: 6, carbs: 18, fat: 4 },
  { name: "Khichdi (1 bowl)", calories: 220, protein: 8, carbs: 38, fat: 4 },
  { name: "Aloo paratha", calories: 300, protein: 6, carbs: 40, fat: 13 },
  { name: "Paneer butter masala (1 bowl)", calories: 400, protein: 16, carbs: 12, fat: 32 },
  { name: "Dhokla (4 pieces)", calories: 160, protein: 6, carbs: 26, fat: 4 },
  { name: "Vada pav", calories: 290, protein: 6, carbs: 40, fat: 12 },
  { name: "Puri", calories: 110, protein: 2, carbs: 12, fat: 6 },
  { name: "Chai with sugar", calories: 90, protein: 2.5, carbs: 12, fat: 3.5 },
  { name: "Lassi (sweet, 1 glass)", calories: 220, protein: 7, carbs: 32, fat: 7 },
  { name: "Gulab jamun (1)", calories: 150, protein: 2, carbs: 22, fat: 6 },
];

const num = (v: string | number | null | undefined) => (v == null || v === "" ? 0 : Number(v));

export interface DayTotals {
  calories: number;
  protein: number;
  carbs: number;
  fat: number;
  meals: number;
  /** Meals with no calorie number, so the total is a floor. */
  unknown: number;
  caffeine: number;
  alcohol: number;
  /** Caffeine after the cut-off time. */
  lateCaffeine: number;
}

export function dayTotals(meals: Meal[], drinks: Drink[], cutoff: string | null = null): DayTotals {
  const t: DayTotals = { calories: 0, protein: 0, carbs: 0, fat: 0, meals: meals.length, unknown: 0, caffeine: 0, alcohol: 0, lateCaffeine: 0 };
  for (const m of meals) {
    if (m.calories == null) t.unknown++;
    t.calories += num(m.calories);
    t.protein += num(m.protein_g);
    t.carbs += num(m.carbs_g);
    t.fat += num(m.fat_g);
  }
  for (const d of drinks) {
    if (d.kind === "caffeine") {
      t.caffeine += num(d.caffeine_mg);
      if (cutoff && d.drunk_at && d.drunk_at.slice(0, 5) >= cutoff.slice(0, 5)) t.lateCaffeine += num(d.caffeine_mg);
    } else t.alcohol += num(d.alcohol_units);
  }
  t.protein = Math.round(t.protein * 10) / 10;
  t.carbs = Math.round(t.carbs * 10) / 10;
  t.fat = Math.round(t.fat * 10) / 10;
  t.alcohol = Math.round(t.alcohol * 10) / 10;
  return t;
}

/** Calories per day for a run of dates (null where nothing was logged). */
export function caloriesByDay(meals: Meal[], dates: string[]): { date: string; calories: number | null }[] {
  const by = new Map<string, number>();
  for (const m of meals) by.set(m.eaten_on, (by.get(m.eaten_on) ?? 0) + num(m.calories));
  return dates.map((date) => ({ date, calories: by.has(date) ? by.get(date)! : null }));
}

export interface FastStatus {
  running: boolean;
  hours: number;
  target: number;
  /** 0 to 1. */
  progress: number;
  reached: boolean;
  /** When the target is reached (ISO). */
  goalAt: string;
}

export function fastStatus(f: Fast, now: Date = new Date()): FastStatus {
  const start = new Date(f.started_at).getTime();
  const end = f.ended_at ? new Date(f.ended_at).getTime() : now.getTime();
  const hours = Math.max(0, (end - start) / 3_600_000);
  return {
    running: !f.ended_at,
    hours,
    target: f.target_hours,
    progress: Math.min(1, hours / f.target_hours),
    reached: hours >= f.target_hours,
    goalAt: new Date(start + f.target_hours * 3_600_000).toISOString(),
  };
}

export function formatHours(h: number): string {
  const total = Math.floor(h * 60);
  const hh = Math.floor(total / 60);
  const mm = total % 60;
  return hh ? `${hh}h ${String(mm).padStart(2, "0")}m` : `${mm}m`;
}

export interface PantryItem {
  id: string;
  name: string;
  quantity: string | number;
  unit: string | null;
  low_at: string | number | null;
  expires_on: string | null;
}

export interface GroceryItem {
  id: string;
  name: string;
  quantity: string | null;
  done: boolean;
  done_at: string | null;
}

export type PantryState = "expired" | "expiring" | "low" | "ok";

/** What needs attention: expired, expiring within 3 days, or running low. */
export function pantryState(p: PantryItem, today: string): PantryState {
  if (p.expires_on && p.expires_on < today) return "expired";
  if (p.expires_on) {
    const days = (Date.parse(`${p.expires_on}T00:00:00Z`) - Date.parse(`${today}T00:00:00Z`)) / 864e5;
    if (days <= 3) return "expiring";
  }
  if (p.low_at != null && p.low_at !== "" && Number(p.quantity) <= Number(p.low_at)) return "low";
  return "ok";
}

/** Grocery names already on the list, ignoring case and spacing, so "Add to list" doesn't double up. */
export function onList(list: GroceryItem[], name: string): boolean {
  const key = name.trim().toLowerCase().replace(/\s+/g, " ");
  return list.some((g) => !g.done && g.name.trim().toLowerCase().replace(/\s+/g, " ") === key);
}

/** Drinks as factors for Patterns: alcohol on a day, and caffeine after your cut-off. */
export function drinkFactors(drinks: Drink[], today: string, cutoff: string | null): Factor[] {
  const out: Factor[] = [];
  const alcohol = drinks.filter((d) => d.kind === "alcohol");
  if (alcohol.length) {
    const days = new Set(alcohol.map((d) => d.drunk_on));
    const first = [...days].sort()[0];
    out.push({
      id: "alcohol",
      day: "on days you drink alcohol",
      night: "on nights after you drink alcohol",
      excludes: [],
      on: (d) => (d < first || d > today ? null : days.has(d)),
      test: { title: "No alcohol for 2 weeks", change: "No alcohol" },
    });
  }
  const caffeine = drinks.filter((d) => d.kind === "caffeine");
  if (cutoff && caffeine.length) {
    const late = new Set(caffeine.filter((d) => d.drunk_at && d.drunk_at.slice(0, 5) >= cutoff.slice(0, 5)).map((d) => d.drunk_on));
    const logged = new Set(caffeine.map((d) => d.drunk_on));
    const first = [...logged].sort()[0];
    if (late.size) {
      out.push({
        id: "late-caffeine",
        day: `on days you have caffeine after ${cutoff}`,
        night: `on nights after caffeine past ${cutoff}`,
        excludes: [],
        on: (d) => (d < first || d > today ? null : late.has(d)),
        test: { title: `No caffeine after ${cutoff}`, change: `No coffee, tea or cola after ${cutoff}` },
      });
    }
  }
  return out;
}
