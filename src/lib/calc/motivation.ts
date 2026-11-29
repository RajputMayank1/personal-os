/**
 * Motivation notifications. Pure, so it can be tested.
 *
 * - A batch of 9 messages is written once a week (Monday) and handed out one
 *   by one: one each morning, plus one in the afternoon for people who turn on
 *   a second message. When the batch runs out, built-in messages fill in.
 * - The morning message reacts to yesterday when there's something to say:
 *   a thank-you after a workout, a goal or a full set of habits, or a gentle
 *   nudge after a slow or stressful day. Never a telling-off.
 */
import { addDays, type ISODate } from "./dates";
import { inWindow, type Reminder } from "./reminders";

export interface Motivation {
  title: string;
  body: string;
}

export const BATCH_SIZE = 9;

/** Built-in messages: used when there's no AI, and to fill in once a week's batch is used up. */
export const LIBRARY: Motivation[] = [
  { title: "Small steps count", body: "You don't need a perfect day. One small thing done well is enough to keep moving." },
  { title: "Start before you're ready", body: "Two minutes is all it takes to begin. The rest usually follows." },
  { title: "Today is a fresh page", body: "Whatever happened yesterday, today starts clean. What's one thing you want to get done?" },
  { title: "Progress, not perfection", body: "A 70% day you actually have beats a 100% day you only plan." },
  { title: "Drink some water", body: "Your brain is mostly water. A glass now is the easiest win of the day." },
  { title: "Pick your one thing", body: "If today only had room for one task, which would it be? Start there." },
  { title: "Move a little", body: "A 10-minute walk lifts your mood and your focus. Fit one in today." },
  { title: "Be kind to yourself", body: "Talk to yourself the way you'd talk to a friend who's trying hard." },
  { title: "Consistency wins", body: "Showing up on the ordinary days is what makes the big changes happen." },
  { title: "Protect your focus", body: "Phone in another room for 25 minutes. See how much you get through." },
  { title: "You've done hard things", body: "Think of something tough you've already got through. Today's list is smaller than that." },
  { title: "Rest is part of the plan", body: "Breaks aren't lost time. They're how you keep going." },
  { title: "Notice the good", body: "Spot one thing today that went right, however small. Write it down tonight." },
  { title: "Make it easy", body: "Set things up so the right choice is the easy one: shoes by the door, book on the pillow." },
  { title: "One percent better", body: "Tiny improvements add up. A little better than yesterday is plenty." },
  { title: "Breathe first", body: "Before you open anything, take three slow breaths. Then begin." },
  { title: "Your future self says thanks", body: "Whatever you do today for your health, money or mind, you'll be glad of later." },
  { title: "Done is better than perfect", body: "Finish the rough version first. You can polish it after." },
  { title: "Keep the streak alive", body: "Even a small version of your habit counts. Don't break the chain today." },
  { title: "Energy follows action", body: "Waiting to feel motivated? Start, and the motivation tends to show up." },
  { title: "Sleep is a superpower", body: "Aim for bed a little earlier tonight. Tomorrow's you will feel it." },
  { title: "Call someone", body: "A short message to a friend or family member can make both your days." },
  { title: "Mind your money", body: "Before you buy something today, give it a 24-hour pause. You might not need it." },
  { title: "Celebrate small wins", body: "Finished something? Take a second to enjoy it before jumping to the next thing." },
  { title: "Make room to think", body: "Ten quiet minutes, no screens. Some of your best ideas need space." },
  { title: "Learn one thing", body: "A page, a lesson, a new word. Something learned today stays with you." },
  { title: "It's okay to start again", body: "Fell off a habit? Today is a perfectly good day to pick it back up." },
  { title: "Your pace is fine", body: "Don't compare your chapter 3 with someone else's chapter 20." },
  { title: "Eat something green", body: "Add one vegetable or fruit to a meal today. Your body will thank you." },
  { title: "Clear one small thing", body: "Reply to that message, file that bill, tidy that desk. Small clutter weighs on you." },
  { title: "Stand up and stretch", body: "Been sitting a while? Stand, stretch your back and roll your shoulders." },
  { title: "Choose calm", body: "You can't control everything today, but you can choose how you meet it." },
  { title: "You're building something", body: "Every log, every habit, every check-in is a brick. Keep stacking." },
  { title: "Go for a walk outside", body: "Daylight in the morning helps you sleep better at night." },
  { title: "Say no to one thing", body: "Protect your time today. Not everything needs a yes." },
  { title: "Finish strong", body: "The last hour of the day can be your best. Pick one thing and close it out." },
  { title: "Be proud of trying", body: "Effort counts, even on the days the results don't show yet." },
  { title: "Gratitude changes the day", body: "Name three things you're grateful for. It takes thirty seconds." },
  { title: "Less scrolling, more living", body: "Swap 15 minutes of scrolling for something you'll remember tomorrow." },
  { title: "Plan tomorrow tonight", body: "Two minutes of planning this evening saves twenty tomorrow morning." },
];

/** The Monday on or before a date (weeks run Monday to Sunday). */
export function weekStart(date: ISODate): ISODate {
  const dow = new Date(`${date}T00:00:00Z`).getUTCDay(); // 0 = Sunday
  return addDays(date, -((dow + 6) % 7));
}

/** A small stable hash, so the same person and day always get the same pick. */
export function hash(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}

/** Picks n different messages from the library for a week, a different set each week. */
export function libraryBatch(week: ISODate, n = BATCH_SIZE): Motivation[] {
  const start = hash(week) % LIBRARY.length;
  // A step that shares no factor with the library size visits every message before repeating.
  const step = [7, 11, 13, 17, 19, 23].find((s) => LIBRARY.length % s !== 0) ?? 1;
  return Array.from({ length: Math.min(n, LIBRARY.length) }, (_, i) => LIBRARY[(start + i * step) % LIBRARY.length]);
}

/** Keeps AI-written messages that are the right shape and length; tops up from the library. */
export function cleanBatch(raw: { title?: unknown; body?: unknown }[], week: ISODate): Motivation[] {
  const seen = new Set<string>();
  const good: Motivation[] = [];
  for (const m of raw) {
    const title = typeof m.title === "string" ? m.title.trim().replace(/\s+/g, " ") : "";
    const body = typeof m.body === "string" ? m.body.trim().replace(/\s+/g, " ") : "";
    if (title.length < 3 || title.length > 60 || body.length < 10 || body.length > 180) continue;
    const key = title.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    good.push({ title, body });
    if (good.length === BATCH_SIZE) break;
  }
  for (const m of libraryBatch(week)) {
    if (good.length >= BATCH_SIZE) break;
    if (!seen.has(m.title.toLowerCase())) good.push(m);
  }
  return good;
}

/** What someone logged yesterday, as far as the morning message cares. */
export interface Yesterday {
  date: ISODate;
  checkedIn: boolean;
  mood: number | null;
  stress: number | null;
  steps: number | null;
  stepsGoal: number;
  workouts: number;
  habitsDue: number;
  habitsDone: number;
  deepMin: number;
  deepGoalMin: number;
  goalsDone: string[];
}

const pick = <T,>(xs: T[], seed: string) => xs[hash(seed) % xs.length];
const quote = (s: string) => `"${s.length > 40 ? `${s.slice(0, 39)}…` : s}"`;

/**
 * A message about yesterday, or null when nothing stands out (the batch
 * message goes out instead). Good news comes first; a gentle nudge only when
 * there's nothing to celebrate. `seed` varies the wording from day to day.
 */
export function smartMessage(y: Yesterday, seed: string): (Motivation & { url: string }) | null {
  const s = `${seed}:${y.date}`;
  if (y.goalsDone.length) {
    const g = y.goalsDone[0];
    return pick(
      [
        { title: "You reached a goal", body: `${quote(g)} is done. Take a moment to enjoy it, then choose what's next.`, url: "/goals" },
        { title: "Goal complete", body: `You finished ${quote(g)} yesterday. That took real effort. What's the next one?`, url: "/goals" },
      ],
      s,
    );
  }
  if (y.workouts > 0) {
    return pick(
      [
        { title: "Yesterday's workout counts", body: "You showed up and moved. Do it again today and it starts to become who you are.", url: "/health" },
        { title: "Nice work yesterday", body: "A workout in the bag. Keep the momentum going: even a short session today counts.", url: "/health" },
        { title: "You trained yesterday", body: "That's the hard part done. Your body's getting stronger. Same again today?", url: "/health" },
      ],
      s,
    );
  }
  if (y.habitsDue >= 2 && y.habitsDone >= y.habitsDue) {
    return pick(
      [
        { title: "Every habit, done", body: `You kept all ${y.habitsDue} habits yesterday. Same again today?`, url: "/habits" },
        { title: "A perfect habits day", body: `${y.habitsDue} out of ${y.habitsDue} yesterday. That's how streaks are built. Keep it going.`, url: "/habits" },
      ],
      s,
    );
  }
  if (y.steps !== null && y.steps >= y.stepsGoal) {
    const n = y.steps.toLocaleString("en-IN");
    return pick(
      [
        { title: `${n} steps yesterday`, body: `You beat your ${y.stepsGoal.toLocaleString("en-IN")}-step goal. A walk today keeps it rolling.`, url: "/health" },
        { title: "Step goal smashed", body: `${n} steps yesterday. Lace up and do it again today.`, url: "/health" },
      ],
      s,
    );
  }
  if (y.deepGoalMin > 0 && y.deepMin >= y.deepGoalMin) {
    const h = Math.floor(y.deepMin / 60);
    const m = Math.round(y.deepMin % 60);
    const t = h ? `${h}h${m ? ` ${m}m` : ""}` : `${m}m`;
    return { title: `${t} of deep work yesterday`, body: "You hit your focus goal. Block out the same time today and protect it.", url: "/focus" };
  }

  // Nothing to celebrate: be gentle.
  if (y.habitsDue >= 2 && y.habitsDone / y.habitsDue < 0.5) {
    return pick(
      [
        { title: "Yesterday was a slow one", body: `${y.habitsDone} of ${y.habitsDue} habits. That's okay. Pick the easiest one and start there today.`, url: "/habits" },
        { title: "Fresh start today", body: "Some days don't go to plan. One habit done today is a win, so start small.", url: "/habits" },
      ],
      s,
    );
  }
  if (y.stress !== null && y.stress >= 4) {
    return pick(
      [
        { title: "Go easy on yourself today", body: "Yesterday felt stressful. A short walk, some water and one small win is plenty.", url: "/" },
        { title: "One thing at a time", body: "Yesterday was a lot. Take a few slow breaths and pick just one thing to start with.", url: "/" },
      ],
      s,
    );
  }
  if (y.mood !== null && y.mood <= 2) {
    return pick(
      [
        { title: "A new day", body: "Yesterday was tough. Be kind to yourself today: get some daylight and do one small thing you enjoy.", url: "/" },
        { title: "Thinking of you", body: "Low days happen to everyone. Today doesn't have to be big to be better.", url: "/" },
      ],
      s,
    );
  }
  if (!y.checkedIn) {
    return { title: "Yesterday got away from you", body: "No check-in yesterday, and that's fine. You can still add it in a minute.", url: `/history/${y.date}` };
  }
  return null;
}

/**
 * The motivation notifications due now for one person.
 * `used` is how many batch messages they've had this week, so each one goes out once.
 */
export function motivationReminders(i: {
  minutes: number;
  date: ISODate;
  userSeed: string;
  morningTime: string | null;
  afternoonTime: string | null;
  smart: boolean;
  yesterday: Yesterday | null;
  batch: Motivation[];
  used: number;
  sent: Set<string>;
}): Reminder[] {
  const out: Reminder[] = [];
  let used = i.used;
  const next = (slot: string): Motivation => {
    const m = i.batch[used] ?? pick(LIBRARY, `${i.userSeed}:${i.date}:${slot}`);
    used++;
    return m;
  };
  const slotSent = (slot: string) => i.sent.has(`motivation:${slot}`) || i.sent.has(`smart:${slot}`);

  if (!slotSent("am") && inWindow(i.morningTime, i.minutes)) {
    const smart = i.smart && i.yesterday ? smartMessage(i.yesterday, i.userSeed) : null;
    if (smart) out.push({ kind: "smart", ref: "am", title: smart.title, body: smart.body, url: smart.url });
    else out.push({ kind: "motivation", ref: "am", ...next("am"), url: "/" });
  }
  if (!slotSent("pm") && inWindow(i.afternoonTime, i.minutes)) {
    out.push({ kind: "motivation", ref: "pm", ...next("pm"), url: "/" });
  }
  return out;
}
