import { EXPENSE_CATEGORIES, INCOME_CATEGORIES } from "@/lib/calc/finance";

/**
 * Understands short notes like "ran 5k, felt great, spent 200 on lunch" and
 * turns each piece into something the app can save. Works offline, in the
 * browser, with no AI service: plain rules for common English and Hinglish.
 */

export type ExpenseCategory = (typeof EXPENSE_CATEGORIES)[number];
export type IncomeCategory = (typeof INCOME_CATEGORIES)[number];

export type LogItem =
  | { kind: "expense"; amount: number; category: ExpenseCategory; description: string }
  | { kind: "income"; amount: number; category: IncomeCategory; description: string }
  | { kind: "water"; ml: number }
  | { kind: "steps"; steps: number }
  | { kind: "weight"; kg: number }
  | { kind: "sleep"; bedtime: string | null; wake_time: string | null }
  | { kind: "mood" | "energy" | "stress"; value: number }
  | { kind: "workout"; text: string }
  | { kind: "habit"; habitId: string; name: string }
  | { kind: "task"; title: string; tomorrow?: boolean }
  | { kind: "win" | "grateful" | "note"; text: string };

export type Parsed = { items: (LogItem & { source: string })[]; unknown: string[] };
export type HabitRef = { id: string; name: string; kind: "build" | "quit" };

// ---------------------------------------------------------------- helpers

const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const tidy = (s: string) => s.replace(/\s+/g, " ").trim();

/** "200", "1,500", "2.5k", "₹ 300" → number. */
function num(s: string): number {
  const m = s.replace(/,/g, "").match(/(\d+(?:\.\d+)?)\s*(k|thousand|hazaar|hazar)?/i);
  if (!m) return NaN;
  return Number(m[1]) * (m[2] ? 1000 : 1);
}

const CURRENCY = /(?:₹|\brs\b\.?|\binr\b|\brupees?\b|\brupay[ea]?\b|\bbucks\b)/i;
const MONEY_NUMBER = /(?:₹|rs\.?\s*|inr\s*)?(\d[\d,]*(?:\.\d+)?\s*(?:k\b|thousand|hazaa?r)?)\s*(?:₹|rs\.?|inr|rupees?|rupay[ea]?|bucks)?/i;
// Units that mean a number is not money.
const OTHER_UNITS = /\d\s*(?:steps?|ml|l\b|ltrs?|litres?|liters?|glass(?:es)?|bottles?|km|kms|kilomet|miles?|kg|kgs|kilos?|pages?|mins?|minutes?|hrs?|hours?|am\b|pm\b|reps?|sets?|times?|x\b|%)/i;

const EXPENSE_WORDS: [ExpenseCategory, RegExp][] = [
  ["Food", /lunch|dinner|breakfast|food|snacks?|chai|tea\b|coffee|zomato|swiggy|blinkit|zepto|restaurant|cafe|pizza|burger|biryani|groceries|grocery|vegetables?|sabzi|milk|doodh|fruits?|meal|dosa|momos|maggi|samosa|juice|sweets/i],
  ["Travel", /uber|ola\b|cab|auto\b|rickshaw|taxi|bus\b|train|metro|flight|rapido|travel|ticket|toll|parking/i],
  ["Fuel", /petrol|diesel|fuel|cng/i],
  ["Bills", /bill|electricity|bijli|recharge|wifi|internet|broadband|mobile|netflix|spotify|prime|hotstar|subscription|emi|insurance|gas cylinder/i],
  ["Rent", /\brent\b|kiraya/i],
  ["Education", /books?\b|course|fees|tuition|class(?:es)?\b|udemy|exam/i],
  ["Health", /medicine|dawai|doctor|pharmacy|chemist|hospital|medical|clinic|test\b|gym\b|protein/i],
  ["Entertainment", /movie|film|cinema|game|concert|party|drinks|beer|outing|show\b/i],
  ["Family", /gift|family|mom|mum|dad|papa|mummy|bhai|sister|wife|husband|kids?/i],
  ["Personal", /haircut|salon|parlour|grooming|cosmetics/i],
  ["Shopping", /shopping|clothes|shoes|amazon|flipkart|myntra|meesho|shirt|jeans|t-?shirt|dress|bag\b|watch\b|phone case|headphones/i],
];

function expenseCategory(text: string): ExpenseCategory {
  for (const [c, re] of EXPENSE_WORDS) if (re.test(text)) return c;
  return "Other";
}
function incomeCategory(text: string): IncomeCategory {
  if (/salary|tankhwah|payroll/i.test(text)) return "Salary";
  if (/freelanc|client|project|consult|tuition|gig/i.test(text)) return "Professional";
  if (/business|sales?\b|shop|dukaan|order/i.test(text)) return "Business";
  return "Other income";
}

/** What the money was for: "on lunch with Rahul" → "Lunch with Rahul". */
function describe(clause: string, verbs: RegExp): string {
  let d = clause
    .replace(verbs, " ")
    .replace(MONEY_NUMBER, " ")
    .replace(CURRENCY, " ")
    .replace(/\b(?:i|today|aaj|on|for|at|in|ka|ke|ki|pe|par|me|mein|from|to|of|kiye|kiya|diye|diya|rupees?)\b/gi, " ");
  d = tidy(d.replace(/[^\p{L}\p{N}\s'&-]/gu, " "));
  return d ? cap(d).slice(0, 200) : "";
}

// ---------------------------------------------------------------- detectors

type Detector = (c: string, ctx: { habits: HabitRef[] }) => LogItem[] | null;

const SPEND_VERBS = /\b(?:spent|spend|spending|paid|pay|paying|bought|buy|purchased|ordered|kharch(?:a|e)?|kharcha|lagaye|lage|cost|gave|donated|lost)\b/gi;
const EARN_VERBS = /\b(?:earned|earn|got paid|received|receive|got|salary|income|credited|made|kamaye|kamaya|mila|mile|refund(?:ed)?|cashback)\b/gi;

const money: Detector = (c) => {
  const hasNumber = /\d/.test(c);
  if (!hasNumber) return null;
  const spend = new RegExp(SPEND_VERBS.source, "i").test(c);
  const earn = new RegExp(EARN_VERBS.source, "i").test(c) && !spend;
  const currency = CURRENCY.test(c);
  const units = OTHER_UNITS.test(c);
  if (units && !currency) return null;
  const amountMatch = c.match(MONEY_NUMBER);
  if (!amountMatch) return null;
  const amount = Math.round(num(amountMatch[1]) * 100) / 100;
  if (!(amount > 0) || amount > 1e9) return null;

  if (earn && (currency || /salary|income|earned|credited|received|kamaye|freelanc|client|cashback|refund/i.test(c))) {
    return [{ kind: "income", amount, category: incomeCategory(c), description: describe(c, EARN_VERBS) }];
  }
  // A bare "lunch 200" counts when the words clearly name a spend.
  if (spend || currency || expenseCategory(c) !== "Other") {
    if (!spend && !currency && /\b(?:ran|run|walked|walk|did|read|slept|weigh|drank)\b/i.test(c)) return null;
    return [{ kind: "expense", amount, category: expenseCategory(c), description: describe(c, SPEND_VERBS) }];
  }
  return null;
};

const water: Detector = (c) => {
  if (!/water|pani|paani|h2o|glass|bottle/i.test(c)) return null;
  if (/\b(?:spent|paid|bought|₹|rs)\b/i.test(c)) return null;
  const m = c.match(/(\d+(?:\.\d+)?|a|an|one|two|three|four|five|six|seven|eight|ek|do|teen|char)\s*(ml|l\b|ltrs?|litres?|liters?|glass(?:es)?|bottles?|cups?|gilas)/i);
  if (!m) return null;
  const words: Record<string, number> = { a: 1, an: 1, one: 1, two: 2, three: 3, four: 4, five: 5, six: 6, seven: 7, eight: 8, ek: 1, do: 2, teen: 3, char: 4 };
  const n = words[m[1].toLowerCase()] ?? Number(m[1]);
  const unit = m[2].toLowerCase();
  const ml = unit === "ml" ? n : /^l|lit|ltr/.test(unit) ? n * 1000 : /bottle/.test(unit) ? n * 500 : n * 250;
  if (!(ml > 0) || ml > 10000) return null;
  return [{ kind: "water", ml: Math.round(ml) }];
};

const steps: Detector = (c) => {
  const m = c.match(/(\d[\d,]*(?:\.\d+)?\s*k?)\s*(?:steps?|kadam)/i) ?? c.match(/steps?\s*(?:count|today)?\s*:?\s*(\d[\d,]*(?:\.\d+)?\s*k?)/i);
  if (!m) return null;
  const n = Math.round(num(m[1]));
  if (!(n > 0) || n > 200000) return null;
  return [{ kind: "steps", steps: n }];
};

const weight: Detector = (c) => {
  const m =
    c.match(/(?:weight|weigh(?:ed|t)?|wajan|vajan|wt)\b\D{0,12}(\d{2,3}(?:\.\d{1,2})?)/i) ??
    c.match(/(?:^|\s)(\d{2,3}(?:\.\d{1,2})?)\s*(?:kg|kgs|kilos?)\b(?!.*(?:lost|gain|lose))/i);
  if (!m) return null;
  if (/\b(?:lost|lose|gain|gained|kam|badh)\b/i.test(c) && !/weigh(?:ed)?|weight is|wajan hai/i.test(c)) return null;
  const kg = Number(m[1]);
  if (kg < 20 || kg > 400) return null;
  return [{ kind: "weight", kg }];
};

/** "11pm", "11:30", "6.45 am" → "23:00" etc. `evening` guesses pm for bedtimes. */
function clock(h: string, m: string | undefined, ap: string | undefined, evening: boolean): string | null {
  let hour = Number(h);
  const min = Number(m ?? 0);
  if (hour > 23 || min > 59) return null;
  const a = ap?.toLowerCase();
  if (a === "pm" && hour < 12) hour += 12;
  else if (a === "am" && hour === 12) hour = 0;
  else if (!a && evening && hour >= 7 && hour <= 11) hour += 12;
  else if (!a && evening && hour === 12) hour = 0;
  return `${String(hour).padStart(2, "0")}:${String(min).padStart(2, "0")}`;
}
const T = String.raw`(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)?`;

const sleep: Detector = (c) => {
  if (!/slept|sleep|soya|soyi|bed|woke|wake|uth[ae]/i.test(c)) return null;
  const range = c.match(new RegExp(String.raw`(?:slept|sleep|soya|soyi|bed)\D{0,12}?${T}\s*(?:to|-|–|till|until|and\s+(?:woke|got)\s*(?:up)?\s*(?:at)?|,?\s*woke\s*(?:up)?\s*(?:at)?)\s*${T}`, "i"));
  if (range) {
    const bed = clock(range[1], range[2], range[3], true);
    const wake = clock(range[4], range[5], range[6], false);
    if (bed && wake) return [{ kind: "sleep", bedtime: bed, wake_time: wake }];
  }
  const bedOnly = c.match(new RegExp(String.raw`(?:slept|went to bed|sleep|soya|soyi)\s*(?:at|by|around)\s*${T}`, "i"));
  const wakeOnly = c.match(new RegExp(String.raw`(?:woke|wake|got up|uth[ae])\s*(?:up)?\s*(?:at|by|around)?\s*${T}`, "i"));
  if (bedOnly || wakeOnly) {
    return [
      {
        kind: "sleep",
        bedtime: bedOnly ? clock(bedOnly[1], bedOnly[2], bedOnly[3], true) : null,
        wake_time: wakeOnly ? clock(wakeOnly[1], wakeOnly[2], wakeOnly[3], false) : null,
      },
    ];
  }
  return null;
};

const MOOD_WORDS: [number, RegExp][] = [
  [5, /\b(?:great|amazing|awesome|fantastic|excellent|wonderful|superb|brilliant|on top of the world|mast|badhiya|zabardast)\b/i],
  [1, /\b(?:terrible|awful|horrible|depressed|miserable|worst|very bad|very low|bahut bura)\b/i],
  [4, /\b(?:good|happy|nice|positive|cheerful|productive|accha|achha|khush)\b/i],
  [2, /\b(?:low|sad|down|bad|rough|tough|upset|lonely|irritated|angry|frustrated|udaas|bura)\b/i],
  [3, /\b(?:ok|okay|alright|meh|fine|normal|average|so-so|theek)\b/i],
];

const feelings: Detector = (c) => {
  const items: LogItem[] = [];
  const score = c.match(/\bmood\s*(?:is|was|:)?\s*([1-5])(?:\s*\/\s*5)?\b/i);
  if (score) items.push({ kind: "mood", value: Number(score[1]) });
  else if (/\b(?:felt|feel|feeling|mood|day was|today was|din)\b/i.test(c) || /\b(?:great|good|bad|okay|ok|amazing|terrible|awful|rough|tough|productive|lovely|sad|happy) day\b/i.test(c)) {
    for (const [v, re] of MOOD_WORDS) {
      if (re.test(c) && !/\bnot\b/i.test(c)) {
        items.push({ kind: "mood", value: v });
        break;
      }
    }
    if (/\bnot (?:good|great|happy)\b/i.test(c)) items.push({ kind: "mood", value: 2 });
  }
  if (/\b(?:tired|exhausted|drained|sleepy|lethargic|thaka|thak gaya|no energy|low energy)\b/i.test(c)) items.push({ kind: "energy", value: 2 });
  else if (/\b(?:energetic|energised|energized|full of energy|high energy|fresh)\b/i.test(c)) items.push({ kind: "energy", value: 4 });
  if (/\b(?:stressed|stressful|anxious|anxiety|tense|overwhelmed|pressure|tension)\b/i.test(c)) items.push({ kind: "stress", value: 4 });
  else if (/\b(?:relaxed|calm|peaceful|chill|stress-free|no stress)\b/i.test(c)) items.push({ kind: "stress", value: 2 });
  return items.length ? items : null;
};

const workout: Detector = (c) => {
  const move = c.match(/\b(ran|run|running|jogged|jog|jogging|walked|walk|cycled|cycling|biked|swam|swimming|hiked|daud[ae]?)\b(?:[^\d]{0,20}?(\d+(?:\.\d+)?)\s*(k\b|km|kms|kilomet\w*|miles?|mins?|minutes?|hrs?|hours?))?/i);
  if (move && (move[2] || /\b(?:ran|run|running|jogged|jogging|cycled|cycling|swam|swimming|hiked)\b/i.test(c))) {
    const verb = move[1].toLowerCase();
    const past: Record<string, string> = { run: "Ran", running: "Ran", jog: "Jogged", jogging: "Jogged", walk: "Walked", cycling: "Cycled", swimming: "Swam", daud: "Ran", daude: "Ran", dauda: "Ran" };
    const label = past[verb] ?? cap(verb);
    const unit = move[3]?.toLowerCase();
    const amt = move[2] ? ` ${move[2]} ${!unit ? "" : /^k$|km|kilomet/.test(unit) ? "km" : /mile/.test(unit) ? (move[2] === "1" ? "mile" : "miles") : /min/.test(unit) ? "min" : "h"}` : "";
    return [{ kind: "workout", text: `${label}${amt}`.trim() }];
  }
  const gym = c.match(/\b(gym|workout|worked out|exercise|exercised|yoga|pilates|hiit|cardio|weights|push-?ups|squats|plank|stretch(?:ed|ing)?|football|cricket|badminton|tennis|basketball|vyayam|kasrat)\b/i);
  if (gym) return [{ kind: "workout", text: tidy(cap(c.replace(/^(?:i|today i|aaj)\s+/i, ""))).slice(0, 80) }];
  return null;
};

const STOP = new Set(["the", "a", "an", "to", "of", "for", "and", "my", "in", "on", "at", "no", "not", "day", "daily", "every", "before", "after", "min", "mins", "minutes", "hour", "hours", "pages", "glasses", "times"]);
const stem = (w: string) => w.toLowerCase().replace(/[^a-z]/g, "").replace(/(?:ing|ed|es|s|e)$/, "").slice(0, 5);

const habit = (c: string, habits: HabitRef[]): LogItem[] => {
  const words = new Set(c.toLowerCase().split(/[^a-z]+/).filter(Boolean).map(stem));
  const negated = /\b(?:no|didn'?t|did not|avoided|skipped|without|zero|nahi|nahin)\b/i.test(c);
  const out: LogItem[] = [];
  for (const h of habits) {
    const key = h.name
      .toLowerCase()
      .split(/[^a-z]+/)
      .filter((w) => w.length >= 3 && !STOP.has(w))
      .map(stem);
    if (!key.length) continue;
    const hits = key.filter((k) => words.has(k)).length;
    // The first meaningful word is usually the action ("read", "walk", "smoking").
    const ok = words.has(key[0]) && hits / key.length >= 0.5;
    if (!ok) continue;
    if (h.kind === "quit" ? negated : !negated) out.push({ kind: "habit", habitId: h.id, name: h.name });
  }
  return out;
};

const text: Detector = (c) => {
  let m = c.match(/^(?:todo|to-do|to do|task|remind me to|reminder|need to|have to|must|don'?t forget to|kal)\s*:?\s+(.+)/i);
  if (m) return [{ kind: "task", title: cap(tidy(m[1])).slice(0, 200) }];
  m = c.match(/\b(?:grateful|thankful|blessed|shukar|shukriya)\b\s*(?:for|to|that|ki)?\s*(.+)?/i);
  if (m) return [{ kind: "grateful", text: cap(tidy(m[1] ?? c)).slice(0, 500) }];
  m = c.match(/^(?:win|wins|small win|proud of|proud that|achieved|achievement|finally)\s*:?\s+(.+)/i);
  if (m) return [{ kind: "win", text: cap(tidy(m[1])).slice(0, 500) }];
  m = c.match(/^(?:note|journal|dear diary|diary)\s*:?\s+(.+)/i);
  if (m) return [{ kind: "note", text: cap(tidy(m[1])).slice(0, 2000) }];
  m = c.match(/^(?:finished|completed|done with|submitted|launched|shipped|passed|cleared|got selected|got the)\b(.+)?/i);
  if (m) return [{ kind: "win", text: cap(tidy(c)).slice(0, 500) }];
  return null;
};

// ---------------------------------------------------------------- main

/** Splits a note into short pieces: "ran 5k, felt great and spent 200 on lunch". */
export function clauses(input: string): string[] {
  return input
    // Thousands separators aren't breaks: "1,500" and "1,50,000".
    .replace(/(?<=\d),(?=\d{2,3}(?!\d))/g, "")
    .split(/[\n;,]+|\.(?=\s|$)|\s+(?:and then|then|and also|also|plus|aur|and|&|but)\s+/i)
    .map((s) => tidy(s.replace(/^[-•*]\s*/, "")))
    .filter((s) => s.length > 1);
}

export function parseLog(input: string, ctx: { habits?: HabitRef[] } = {}): Parsed {
  const habits = ctx.habits ?? [];
  const items: Parsed["items"] = [];
  const unknown: string[] = [];
  // A note that starts with a journal word keeps its commas.
  const whole = text(tidy(input), { habits });
  const pieces = whole && whole[0].kind !== "task" && /^(?:note|journal|dear diary|diary|grateful|thankful)\b/i.test(input.trim()) ? [] : clauses(input.slice(0, 2000));
  if (!pieces.length && whole) items.push({ ...whole[0], source: tidy(input) });

  for (const c of pieces) {
    const found: LogItem[] = [];
    const t = text(c, { habits });
    if (t && t[0].kind === "task") found.push(...t);
    else {
      for (const d of [sleep, water, steps, weight, workout, money]) {
        const r = d(c, { habits });
        if (r) {
          found.push(...r);
          if (d === money || d === sleep || d === water) break;
        }
      }
      found.push(...(feelings(c, { habits }) ?? []));
      found.push(...habit(c, habits));
      if (t) found.push(...t);
    }
    if (found.length) for (const f of found) items.push({ ...f, source: c });
    else unknown.push(c);
  }

  // "slept 7 hours, woke up at 6:30" → bedtime 23:30.
  const hoursIdx = unknown.findIndex((u) => /\b(?:slept|sleep|soya|neend)\b\D{0,10}(\d+(?:\.\d+)?)\s*(?:h|hrs?|hours?|ghante)\b/i.test(u));
  const wake = items.find((i): i is Extract<Parsed["items"][number], { kind: "sleep" }> => i.kind === "sleep" && !!i.wake_time && !i.bedtime);
  if (hoursIdx >= 0 && wake) {
    const h = Number(unknown[hoursIdx].match(/(\d+(?:\.\d+)?)\s*(?:h|hrs?|hours?|ghante)/i)![1]);
    if (h > 0 && h < 16) {
      const [wh, wm] = wake.wake_time!.split(":").map(Number);
      const mins = (((wh * 60 + wm - Math.round(h * 60)) % 1440) + 1440) % 1440;
      wake.bedtime = `${String(Math.floor(mins / 60)).padStart(2, "0")}:${String(mins % 60).padStart(2, "0")}`;
      unknown.splice(hoursIdx, 1);
    }
  }

  // One value per day for these: keep the last mention.
  const single = new Set(["steps", "weight", "mood", "energy", "stress", "sleep"]);
  const seen = new Map<string, number>();
  items.forEach((it, i) => {
    const key = it.kind === "habit" ? `habit:${it.habitId}` : single.has(it.kind) ? it.kind : null;
    if (key) seen.set(key, i);
  });
  const kept = items.filter((it, i) => {
    const key = it.kind === "habit" ? `habit:${it.habitId}` : single.has(it.kind) ? it.kind : null;
    return !key || seen.get(key) === i;
  });
  return { items: kept, unknown };
}
