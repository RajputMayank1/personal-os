import { EXPENSE_CATEGORIES, INCOME_CATEGORIES } from "@/lib/calc/finance";
import { addDays, type ISODate } from "@/lib/calc/dates";
import { parseLog, type HabitRef, type Parsed } from "@/lib/quicklog/parse";

/**
 * Universal capture: one line, typed anywhere (Ctrl/Cmd+K), filed in the
 * right place. Works offline with plain rules.
 *
 *   "Spend 450 coffee #food"            → expense ₹450, Food
 *   "Submit report tomorrow 5pm !high"  → task due tomorrow 17:00, high priority
 *   "note: gift ideas for Riya #ideas"  → a note labelled "ideas"
 *   "ran 5k, slept 7h, mood 4"          → Quick log (workout, sleep, mood)
 *   "Call the bank"                     → a task in your inbox
 */

export type Repeat = "daily" | "weekdays" | "weekly" | "monthly";
export type Priority = 1 | 2 | 3 | 4;
type ExpenseCategory = (typeof EXPENSE_CATEGORIES)[number];
type IncomeCategory = (typeof INCOME_CATEGORIES)[number];

export type Capture =
  | { kind: "task"; title: string; due_date: ISODate | null; due_time: string | null; priority: Priority; repeat: Repeat | null; tags: string[]; project_id: string | null; project: string | null }
  | { kind: "expense"; amount: number; category: ExpenseCategory; description: string; tags: string[]; date: ISODate }
  | { kind: "income"; amount: number; category: IncomeCategory; description: string; tags: string[]; date: ISODate }
  | { kind: "note"; title: string | null; body: string; labels: string[] }
  | { kind: "log"; items: Parsed["items"] };

export type CaptureContext = { today: ISODate; habits?: HabitRef[]; projects?: { id: string; name: string }[] };

const tidy = (s: string) => s.replace(/\s+/g, " ").trim();
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const slug = (s: string) => s.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");

// ---------------------------------------------------------------- pieces

/** "#food #Work-trip" → ["food", "work-trip"], and the text without them. */
export function takeTags(text: string): { rest: string; tags: string[] } {
  const tags: string[] = [];
  const rest = text.replace(/(^|\s)#([\p{L}\p{N}_-]{1,30})(?=\s|$|[,.;!?])/gu, (_, sp: string, t: string) => {
    const tag = t.toLowerCase();
    if (!tags.includes(tag) && tags.length < 10) tags.push(tag);
    return sp;
  });
  return { rest: tidy(rest), tags };
}

/** "!high", "!!", "p1" → 1 (highest) to 4 (someday). Default 2. */
export function takePriority(text: string): { rest: string; priority: Priority | null } {
  let priority: Priority | null = null;
  const words: Record<string, Priority> = { high: 1, h: 1, urgent: 1, top: 1, "1": 1, medium: 2, med: 2, m: 2, normal: 2, "2": 2, low: 3, l: 3, "3": 3, someday: 4, "4": 4 };
  let rest = text.replace(/(^|\s)!(high|h|urgent|top|medium|med|m|normal|low|l|someday|[1-4])(?=\s|$)/i, (_, sp: string, w: string) => {
    priority = words[w.toLowerCase()];
    return sp;
  });
  if (priority == null) {
    rest = rest.replace(/(^|\s)(!{1,3})(?=\s|$)/, (_, sp: string, b: string) => {
      priority = (b.length >= 1 ? 1 : 2) as Priority;
      return sp;
    });
  }
  if (priority == null) {
    rest = rest.replace(/(^|\s)p([1-4])(?=\s|$)/i, (_, sp: string, n: string) => {
      priority = Number(n) as Priority;
      return sp;
    });
  }
  return { rest: tidy(rest), priority };
}

const WEEKDAYS = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"];
const WD = String.raw`(sun|mon|tue|tues|wed|thu|thur|thurs|fri|sat)(?:day|nesday|sday|rsday|urday)?`;
const MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
const MON = String.raw`(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*`;
const dow = (d: ISODate) => new Date(`${d}T00:00:00Z`).getUTCDay();
const wdIndex = (w: string) => WEEKDAYS.findIndex((x) => x.startsWith(w.toLowerCase().slice(0, 3)));

/** The next date (after today) that falls on a weekday. */
function nextWeekday(today: ISODate, target: number, skipThisWeek = false): ISODate {
  let diff = (target - dow(today) + 7) % 7 || 7;
  if (skipThisWeek && diff < 7) diff += 7;
  return addDays(today, diff);
}

function makeDate(today: ISODate, day: number, month: number, year?: number): ISODate | null {
  if (!(day >= 1 && day <= 31 && month >= 1 && month <= 12)) return null;
  let y = year ?? Number(today.slice(0, 4));
  if (y < 100) y += 2000;
  const iso = `${y}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}` as ISODate;
  if (new Date(`${iso}T00:00:00Z`).getUTCDate() !== day) return null;
  // "5 Jan" typed in December means next January.
  if (!year && iso < today) return makeDate(today, day, month, y + 1);
  return iso;
}

/** Dates and repeats: "tomorrow", "fri", "next monday", "in 3 days", "12 dec", "12/1", "every week". */
export function takeDate(text: string, today: ISODate): { rest: string; date: ISODate | null; repeat: Repeat | null } {
  let date: ISODate | null = null;
  let repeat: Repeat | null = null;
  let rest = ` ${text} `;
  const take = (re: RegExp, fn: (m: RegExpMatchArray) => void) => {
    if (date && !re.source.includes("every")) return;
    const m = rest.match(re);
    if (!m) return;
    fn(m);
    rest = rest.replace(m[0], " ");
  };

  // Repeats first: "every day", "daily", "every weekday", "every monday", "monthly".
  take(/\s(?:every\s*day|daily|everyday)(?=\s)/i, () => (repeat = "daily"));
  if (!repeat) take(/\s(?:every\s*weekday|weekdays)(?=\s)/i, () => (repeat = "weekdays"));
  if (!repeat)
    take(new RegExp(String.raw`\severy\s+${WD}(?=\s)`, "i"), (m) => {
      repeat = "weekly";
      date = nextWeekday(addDays(today, -1), wdIndex(m[1]));
    });
  if (!repeat) take(/\s(?:every\s*week|weekly)(?=\s)/i, () => (repeat = "weekly"));
  if (!repeat) take(/\s(?:every\s*month|monthly)(?=\s)/i, () => (repeat = "monthly"));

  take(/\s(?:on\s+|by\s+|due\s+)?(?:day after tomorrow|parso)(?=\s)/i, () => (date = addDays(today, 2)));
  take(/\s(?:on\s+|by\s+|due\s+)?(?:tomorrow|tmrw|tmr|tomo|kal)(?=\s)/i, () => (date = addDays(today, 1)));
  take(/\s(?:on\s+|by\s+|due\s+)?(?:today|tonight|aaj)(?=\s)/i, () => (date = today));
  take(/\s(?:on\s+|by\s+|due\s+)?yesterday(?=\s)/i, () => (date = addDays(today, -1)));
  take(/\sin\s+(\d{1,3}|a|an|one|two|three)\s+(day|days|week|weeks|month|months)(?=\s)/i, (m) => {
    const n = ({ a: 1, an: 1, one: 1, two: 2, three: 3 } as Record<string, number>)[m[1].toLowerCase()] ?? Number(m[1]);
    const unit = m[2].toLowerCase();
    if (unit.startsWith("day")) date = addDays(today, n);
    else if (unit.startsWith("week")) date = addDays(today, n * 7);
    else {
      const d = new Date(`${today}T00:00:00Z`);
      d.setUTCMonth(d.getUTCMonth() + n);
      date = d.toISOString().slice(0, 10) as ISODate;
    }
  });
  take(/\s(?:by\s+)?next\s+week(?=\s)/i, () => (date = nextWeekday(today, 1)));
  take(/\s(?:by\s+)?(?:this\s+)?weekend(?=\s)/i, () => (date = dow(today) === 6 ? today : nextWeekday(today, 6)));
  take(new RegExp(String.raw`\s(?:on\s+|by\s+|due\s+)?next\s+${WD}(?=\s)`, "i"), (m) => (date = nextWeekday(today, wdIndex(m[1]), true)));
  take(new RegExp(String.raw`\s(?:on\s+|by\s+|due\s+|this\s+)?${WD}(?=\s)`, "i"), (m) => (date = nextWeekday(today, wdIndex(m[1]))));
  take(/\s(\d{4})-(\d{2})-(\d{2})(?=\s)/, (m) => (date = makeDate(today, Number(m[3]), Number(m[2]), Number(m[1]))));
  take(new RegExp(String.raw`\s(?:on\s+|by\s+|due\s+)?(\d{1,2})(?:st|nd|rd|th)?\s+${MON}(?:\s+(\d{4}))?(?=\s)`, "i"), (m) => (date = makeDate(today, Number(m[1]), MONTHS.indexOf(m[2].slice(0, 3).toLowerCase()) + 1, m[3] ? Number(m[3]) : undefined)));
  take(new RegExp(String.raw`\s(?:on\s+|by\s+|due\s+)?${MON}\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?(?=\s)`, "i"), (m) => (date = makeDate(today, Number(m[2]), MONTHS.indexOf(m[1].slice(0, 3).toLowerCase()) + 1, m[3] ? Number(m[3]) : undefined)));
  // Day first, as written in India: 12/1 is 12 January.
  take(/\s(?:on\s+|by\s+|due\s+)?(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?(?=\s)/, (m) => (date = makeDate(today, Number(m[1]), Number(m[2]), m[3] ? Number(m[3]) : undefined)));

  return { rest: tidy(rest), date, repeat };
}

/** Times: "5pm", "5:30 pm", "17:00", "at 9", "noon", "morning". */
export function takeTime(text: string): { rest: string; time: string | null } {
  let time: string | null = null;
  let rest = ` ${text} `;
  const fmt = (h: number, m: number) => `${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}`;
  const tries: [RegExp, (m: RegExpMatchArray) => string | null][] = [
    [/\s(?:at\s+|by\s+|@\s*)?(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)(?=\s)/i, (m) => {
      let h = Number(m[1]);
      const min = Number(m[2] ?? 0);
      if (h < 1 || h > 12 || min > 59) return null;
      if (m[3].toLowerCase() === "pm" && h < 12) h += 12;
      if (m[3].toLowerCase() === "am" && h === 12) h = 0;
      return fmt(h, min);
    }],
    [/\s(?:at\s+|by\s+|@\s*)?([01]?\d|2[0-3]):([0-5]\d)(?=\s)/, (m) => fmt(Number(m[1]), Number(m[2]))],
    // "at 9": 7 to 11 in the morning, 1 to 6 in the afternoon.
    [/\s(?:at|@)\s*(\d{1,2})(?=\s)/i, (m) => {
      const h = Number(m[1]);
      if (h < 1 || h > 12) return null;
      return fmt(h <= 6 ? h + 12 : h === 12 ? 12 : h, 0);
    }],
    [/\s(?:at\s+)?noon(?=\s)/i, () => "12:00"],
    [/\s(?:in the |this )?morning(?=\s)/i, () => "09:00"],
    [/\s(?:in the |this )?afternoon(?=\s)/i, () => "14:00"],
    [/\s(?:in the |this )?evening(?=\s)/i, () => "18:00"],
  ];
  for (const [re, fn] of tries) {
    const m = rest.match(re);
    if (!m) continue;
    const t = fn(m);
    if (!t) continue;
    time = t;
    rest = rest.replace(m[0], " ");
    break;
  }
  return { rest: tidy(rest), time };
}

// ---------------------------------------------------------------- main

const NOTE_PREFIX = /^(?:note|idea|ideas|thought|n)\s*:\s*/i;
const TASK_PREFIX = /^(?:task|todo|to-do|to do|t|remind me to|reminder|don'?t forget to)\s*:?\s+/i;
const MONEY_START = /^(?:spend|spent|paid|pay|bought|expense|kharcha|-\s*(?=[\d₹]))|^(?:earned|income|received|got paid|salary|\+\s*(?=[\d₹]))/i;

function categoryFromTags<T extends string>(tags: string[], list: readonly T[]): { category: T | null; tags: string[] } {
  for (const t of tags) {
    const hit = list.find((c) => slug(c) === slug(t) || (slug(c).endsWith("income") && slug(t) === slug(c).replace("income", "")));
    if (hit) return { category: hit, tags: tags.filter((x) => x !== t) };
  }
  return { category: null, tags };
}

/** Works out what a captured line is and where it goes. */
export function parseCapture(input: string, ctx: CaptureContext): Capture | null {
  const raw = tidy(input.slice(0, 2000));
  if (raw.length < 2) return null;

  // A note: "note: ..." keeps everything after the first line as the body.
  if (NOTE_PREFIX.test(raw)) {
    const { rest, tags } = takeTags(input.trim().replace(NOTE_PREFIX, ""));
    const lines = rest.split(/\n/);
    const title = lines.length > 1 ? tidy(lines[0]).slice(0, 120) : null;
    const body = (lines.length > 1 ? lines.slice(1).join("\n") : rest).trim();
    if (!body && !title) return null;
    return { kind: "note", title, body: body || title || "", labels: tags };
  }

  const { rest: noTags, tags } = takeTags(raw);
  const forcedTask = TASK_PREFIX.test(noTags);
  const moneyFirst = !forcedTask && MONEY_START.test(noTags) && /\d/.test(noTags);

  // Money with tags: "Spend 450 coffee #food".
  if (moneyFirst) {
    const { rest: noDate, date } = takeDate(noTags, ctx.today);
    const r = parseLog(noDate);
    const m = r.items.length === 1 ? r.items[0] : null;
    if (m && (m.kind === "expense" || m.kind === "income")) {
      const when = date && date <= ctx.today ? date : ctx.today;
      if (m.kind === "expense") {
        const c = categoryFromTags(tags, EXPENSE_CATEGORIES);
        return { kind: "expense", amount: m.amount, category: c.category ?? m.category, description: m.description, tags: c.tags, date: when };
      }
      const c = categoryFromTags(tags, INCOME_CATEGORIES);
      return { kind: "income", amount: m.amount, category: c.category ?? m.category, description: m.description, tags: c.tags, date: when };
    }
  }

  // A task: an explicit "todo:", or a date, time, repeat or priority.
  const p = takePriority(noTags.replace(TASK_PREFIX, ""));
  const d = takeDate(p.rest, ctx.today);
  const t = takeTime(d.rest);
  const looksLikeTask = forcedTask || p.priority != null || (d.date != null && d.date >= ctx.today) || d.repeat != null || t.time != null;

  if (!looksLikeTask) {
    // Anything Quick log understands: "ran 5k, slept 11 to 6, spent 200 on lunch".
    const r = parseLog(noTags, { habits: ctx.habits });
    if (r.items.length && r.unknown.length === 0) {
      const only = r.items.length === 1 ? r.items[0] : null;
      if (only && (only.kind === "expense" || only.kind === "income")) {
        const c = only.kind === "expense" ? categoryFromTags(tags, EXPENSE_CATEGORIES) : categoryFromTags(tags, INCOME_CATEGORIES);
        return only.kind === "expense"
          ? { kind: "expense", amount: only.amount, category: (c.category as ExpenseCategory | null) ?? only.category, description: only.description, tags: c.tags, date: ctx.today }
          : { kind: "income", amount: only.amount, category: (c.category as IncomeCategory | null) ?? only.category, description: only.description, tags: c.tags, date: ctx.today };
      }
      if (only?.kind === "task") return task(only.title, null, null, null, null, tags, ctx);
      return { kind: "log", items: r.items };
    }
  }

  // Everything else is a task: dated ones are scheduled, the rest go to the inbox.
  const title = t.rest.replace(/^(?:to\s+)/i, "").replace(/\s+(?:on|at|by|due)$/i, "");
  if (!title) return null;
  return task(title, d.date && d.date >= ctx.today ? d.date : t.time ? ctx.today : null, t.time, p.priority, d.repeat, tags, ctx);
}

function task(title: string, due: ISODate | null, time: string | null, priority: Priority | null, repeat: Repeat | null, tags: string[], ctx: CaptureContext): Capture {
  // A tag that names a project files the task there.
  let project: { id: string; name: string } | null = null;
  let rest = tags;
  for (const tg of tags) {
    const hit = ctx.projects?.find((pr) => slug(pr.name) === slug(tg));
    if (hit) {
      project = hit;
      rest = tags.filter((x) => x !== tg);
      break;
    }
  }
  // A repeat with no date starts today.
  const due_date = due ?? (repeat ? ctx.today : null);
  return { kind: "task", title: cap(tidy(title)).slice(0, 200), due_date, due_time: time, priority: priority ?? 2, repeat, tags: rest, project_id: project?.id ?? null, project: project?.name ?? null };
}

/** A one-line summary of where a capture will go, for the preview. */
export function describeCapture(c: Capture, money: (n: number) => string, today: ISODate): string {
  switch (c.kind) {
    case "task": {
      const when = c.due_date ? (c.due_date === today ? "today" : c.due_date === addDays(today, 1) ? "tomorrow" : new Date(`${c.due_date}T00:00:00Z`).toLocaleDateString("en-IN", { weekday: "short", day: "numeric", month: "short", timeZone: "UTC" })) : null;
      const bits = [
        c.project ? `in ${c.project}` : c.due_date ? null : "to your inbox",
        when ? `due ${when}${c.due_time ? ` at ${c.due_time}` : ""}` : null,
        c.repeat ? `repeats ${c.repeat === "weekdays" ? "on weekdays" : c.repeat}` : null,
        c.priority === 1 ? "high priority" : c.priority === 3 ? "low priority" : c.priority === 4 ? "someday" : null,
        c.tags.length ? c.tags.map((t) => `#${t}`).join(" ") : null,
      ].filter(Boolean);
      return `Task: ${c.title}${bits.length ? ` · ${bits.join(" · ")}` : ""}`;
    }
    case "expense":
    case "income":
      return `${c.kind === "expense" ? "Spent" : "Earned"} ${money(c.amount)} · ${c.category}${c.description ? ` · ${c.description}` : ""}${c.date !== today ? ` · ${c.date}` : ""}${c.tags.length ? ` · ${c.tags.map((t) => `#${t}`).join(" ")}` : ""}`;
    case "note":
      return `Note: ${c.title ?? c.body.slice(0, 60)}${c.labels.length ? ` · ${c.labels.map((t) => `#${t}`).join(" ")}` : ""}`;
    case "log":
      return `Log ${c.items.length} ${c.items.length === 1 ? "thing" : "things"}: ${c.items.map((i) => i.kind).join(", ")}`;
  }
}
