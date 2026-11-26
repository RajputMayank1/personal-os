import { addDays } from "./dates";

export type LifeKind = "document" | "insurance" | "warranty" | "vehicle" | "home" | "other";

export interface LifeItem {
  id: string;
  kind: LifeKind;
  title: string;
  due_date: string;
  repeat_months: number | null;
  remind_days: number;
  note: string | null;
  archived: boolean;
}
export interface Person {
  id: string;
  name: string;
  relation: string | null;
  birthday_month: number | null;
  birthday_day: number | null;
  birth_year: number | null;
  contact_every_days: number | null;
  last_contacted: string | null;
  gift_ideas: string | null;
  note: string | null;
  archived: boolean;
}

export const LIFE_KINDS: { id: LifeKind; label: string; emoji: string }[] = [
  { id: "document", label: "Document", emoji: "🪪" },
  { id: "insurance", label: "Insurance", emoji: "🛡️" },
  { id: "warranty", label: "Warranty", emoji: "🧾" },
  { id: "vehicle", label: "Vehicle", emoji: "🚗" },
  { id: "home", label: "Home", emoji: "🏠" },
  { id: "other", label: "Other", emoji: "📌" },
];
export const kindInfo = (k: LifeKind) => LIFE_KINDS.find((x) => x.id === k) ?? LIFE_KINDS[5];

/** Common things with sensible renewal and reminder defaults. */
export const LIFE_IDEAS: { title: string; kind: LifeKind; repeat: number | null; remind: number; hint: string }[] = [
  { title: "Passport", kind: "document", repeat: null, remind: 180, hint: "Many countries want 6 months left on it" },
  { title: "Driving licence", kind: "document", repeat: null, remind: 60, hint: "" },
  { title: "Car insurance", kind: "insurance", repeat: 12, remind: 30, hint: "" },
  { title: "Health insurance", kind: "insurance", repeat: 12, remind: 30, hint: "" },
  { title: "Car service", kind: "vehicle", repeat: 6, remind: 14, hint: "" },
  { title: "PUC certificate", kind: "vehicle", repeat: 6, remind: 7, hint: "" },
  { title: "Bike service", kind: "vehicle", repeat: 4, remind: 7, hint: "" },
  { title: "Phone warranty", kind: "warranty", repeat: null, remind: 30, hint: "" },
  { title: "Water purifier service", kind: "home", repeat: 6, remind: 7, hint: "" },
];

export const daysBetween = (from: string, to: string) => Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 864e5);

/** Adds months, keeping the day where it exists (31 Jan + 1 month = 28/29 Feb). */
export function addMonths(date: string, months: number): string {
  const [y, m, d] = date.split("-").map(Number);
  const total = y * 12 + (m - 1) + months;
  const ny = Math.floor(total / 12);
  const nm = (total % 12) + 1;
  const last = new Date(Date.UTC(ny, nm, 0)).getUTCDate();
  return `${ny}-${String(nm).padStart(2, "0")}-${String(Math.min(d, last)).padStart(2, "0")}`;
}

/** The next due date after marking it renewed or done today. Null for one-off things. */
export function nextDue(item: Pick<LifeItem, "due_date" | "repeat_months">, today: string): string | null {
  if (!item.repeat_months) return null;
  let d = addMonths(item.due_date, item.repeat_months);
  while (d <= today) d = addMonths(d, item.repeat_months);
  return d;
}

export type Urgency = "overdue" | "soon" | "later";
export function urgency(item: Pick<LifeItem, "due_date" | "remind_days">, today: string): { days: number; urgency: Urgency } {
  const days = daysBetween(today, item.due_date);
  return { days, urgency: days < 0 ? "overdue" : days <= item.remind_days ? "soon" : "later" };
}

export function whenText(days: number, verb = "Due"): string {
  const expires = /^expires$/i.test(verb);
  const past = (n: number) => (expires ? `${verb === "expires" ? "e" : "E"}xpired ${n === 1 ? "yesterday" : `${n} days ago`}` : `${n} ${n === 1 ? "day" : "days"} overdue`);
  if (days < 0) return past(-days);
  if (days === 0) return `${verb} today`;
  if (days === 1) return `${verb} tomorrow`;
  if (days < 60) return `${verb} in ${days} days`;
  const months = Math.round(days / 30.4);
  return `${verb} in ${months} months`;
}

const isLeap = (y: number) => (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;

/** The next birthday on or after today (29 Feb is celebrated on 28 Feb in other years). */
export function nextBirthday(p: Pick<Person, "birthday_month" | "birthday_day" | "birth_year">, today: string): { date: string; days: number; turns: number | null } | null {
  if (!p.birthday_month || !p.birthday_day) return null;
  const year = Number(today.slice(0, 4));
  const on = (y: number) => {
    const day = p.birthday_month === 2 && p.birthday_day === 29 && !isLeap(y) ? 28 : p.birthday_day!;
    return `${y}-${String(p.birthday_month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
  };
  const date = on(year) >= today ? on(year) : on(year + 1);
  const y = Number(date.slice(0, 4));
  return { date, days: daysBetween(today, date), turns: p.birth_year ? y - p.birth_year : null };
}

/** How many days past "time to get in touch" (0 = today); null when not due or not set. */
export function contactOverdue(p: Pick<Person, "contact_every_days" | "last_contacted">, today: string, added?: string): number | null {
  if (!p.contact_every_days) return null;
  const since = p.last_contacted ?? added ?? today;
  const due = addDays(since, p.contact_every_days);
  return due <= today ? daysBetween(due, today) : null;
}

export const giftList = (s: string | null) => (s ?? "").split("\n").map((x) => x.trim()).filter(Boolean);

export interface LifeAlert {
  key: string;
  text: string;
  href: string;
  tone: "bad" | "warn" | "info";
}

/** What needs attention now: overdue or soon items, birthdays this week, people to get in touch with. */
export function lifeAlerts(items: LifeItem[], people: (Person & { created_at?: string })[], today: string): LifeAlert[] {
  const out: (LifeAlert & { sort: number })[] = [];
  for (const it of items.filter((x) => !x.archived)) {
    const u = urgency(it, today);
    if (u.urgency === "later") continue;
    const verb = it.kind === "document" || it.kind === "warranty" ? "Expires" : it.kind === "insurance" ? "Renews" : "Due";
    out.push({ key: `item:${it.id}`, text: `${it.title}: ${whenText(u.days, verb)}`, href: "/life", tone: u.days < 0 ? "bad" : u.days <= 7 ? "warn" : "info", sort: u.days });
  }
  for (const p of people.filter((x) => !x.archived)) {
    const b = nextBirthday(p, today);
    if (b && b.days <= 7) {
      const gifts = giftList(p.gift_ideas).length;
      const turns = b.turns ? ` (turns ${b.turns})` : "";
      const when = b.days === 0 ? "today" : b.days === 1 ? "tomorrow" : `in ${b.days} days`;
      out.push({ key: `bday:${p.id}`, text: `${p.name}'s birthday ${when}${turns}${gifts && b.days > 0 ? ` · ${gifts} gift ${gifts === 1 ? "idea" : "ideas"}` : ""}`, href: "/life#people", tone: b.days === 0 ? "warn" : "info", sort: b.days - 0.5 });
    }
    const over = contactOverdue(p, today, p.created_at?.slice(0, 10));
    if (over !== null) out.push({ key: `touch:${p.id}`, text: `Get in touch with ${p.name}${over > 0 ? ` (${over} ${over === 1 ? "day" : "days"} past)` : ""}`, href: "/life#people", tone: "info", sort: 3 + over / 100 });
  }
  return out.sort((a, b) => a.sort - b.sort).map(({ sort: _sort, ...a }) => a);
}

/**
 * The morning notification: only on days something crosses a milestone, so it
 * doesn't nag daily. Items: when the reminder window opens, a week before,
 * the day before and the day. Birthdays: a week before (if you have gift
 * ideas), the day before and the day. Keeping in touch: the day it's due,
 * then weekly.
 */
export function lifeMilestones(items: LifeItem[], people: (Person & { created_at?: string })[], today: string): string[] {
  const lines: string[] = [];
  for (const it of items.filter((x) => !x.archived)) {
    const d = daysBetween(today, it.due_date);
    const verb = it.kind === "document" || it.kind === "warranty" ? "expires" : "due";
    if (([it.remind_days, 7, 1, 0].includes(d) && d <= it.remind_days) || (d < 0 && -d % 7 === 0)) lines.push(`${it.title} ${whenText(d, verb)}`);
  }
  for (const p of people.filter((x) => !x.archived)) {
    const b = nextBirthday(p, today);
    if (b && (b.days === 0 || b.days === 1 || (b.days === 7 && giftList(p.gift_ideas).length))) lines.push(`${p.name}'s birthday ${b.days === 0 ? "today 🎂" : b.days === 1 ? "tomorrow" : "in a week"}`);
    const over = contactOverdue(p, today, p.created_at?.slice(0, 10));
    if (over !== null && over % 7 === 0) lines.push(`Time to get in touch with ${p.name}`);
  }
  return lines;
}

export interface Interaction {
  id: string;
  person_id: string;
  happened_on: string;
  kind: "call" | "meet" | "message" | "talk";
  note: string | null;
}
export interface Favor {
  id: string;
  person_id: string;
  direction: "i_owe" | "they_owe";
  what: string;
  amount: string | number | null;
  happened_on: string;
  settled_on: string | null;
}
export const INTERACTION_KINDS: { id: Interaction["kind"]; label: string; emoji: string }[] = [
  { id: "talk", label: "Talked", emoji: "💬" },
  { id: "call", label: "Call", emoji: "📞" },
  { id: "meet", label: "Met up", emoji: "🤝" },
  { id: "message", label: "Messages", emoji: "✉️" },
];

/** Open favors as money and things, each way. */
export function favorBalance(favors: Favor[]) {
  const open = favors.filter((f) => !f.settled_on);
  const sum = (d: Favor["direction"]) => open.filter((f) => f.direction === d && f.amount != null).reduce((s, f) => s + Number(f.amount), 0);
  return {
    iOwe: open.filter((f) => f.direction === "i_owe").length,
    theyOwe: open.filter((f) => f.direction === "they_owe").length,
    iOweMoney: sum("i_owe"),
    theyOweMoney: sum("they_owe"),
  };
}
