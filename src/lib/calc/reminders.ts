/** Which reminder notifications are due for one person right now. Pure, so it can be tested. */

export interface Reminder {
  kind: string;
  /** Tells apart several reminders of one kind on the same day. */
  ref: string;
  title: string;
  body: string;
  url: string;
}

/** The date and minutes since midnight in a time zone. */
export function localClock(now: Date, timeZone: string): { date: string; minutes: number } {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-CA", { timeZone, year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hourCycle: "h23" })
      .formatToParts(now)
      .map((p) => [p.type, p.value]),
  );
  return { date: `${parts.year}-${parts.month}-${parts.day}`, minutes: Number(parts.hour) * 60 + Number(parts.minute) };
}

const toMinutes = (t: string) => {
  const [h, m] = t.split(":").map(Number);
  return h * 60 + m;
};

/**
 * A reminder set for `time` can go out from that time until 3 hours later, so
 * a late or missed run still sends it, but never in the middle of the night.
 */
export const WINDOW_MIN = 180;
export function inWindow(time: string | null | undefined, minutes: number): boolean {
  if (!time) return false;
  const t = toMinutes(time);
  return minutes >= t && minutes < t + WINDOW_MIN;
}

export function listNames(names: string[], max = 3): string {
  if (names.length <= max) return names.join(", ");
  return `${names.slice(0, max).join(", ")} and ${names.length - max} more`;
}

export function dailyReminders(i: {
  minutes: number;
  checkinTime: string | null;
  habitTime: string | null;
  checkedIn: boolean;
  habitsLeft: string[];
  sent: Set<string>;
}): Reminder[] {
  const out: Reminder[] = [];
  if (!i.checkedIn && !i.sent.has("checkin:") && inWindow(i.checkinTime, i.minutes)) {
    out.push({ kind: "checkin", ref: "", title: "Time to log your day", body: "A minute to note how today went: mood, sleep, money and a win.", url: "/#checkin" });
  }
  if (i.habitsLeft.length && !i.sent.has("habits:") && inWindow(i.habitTime, i.minutes)) {
    const n = i.habitsLeft.length;
    out.push({
      kind: "habits",
      ref: "",
      title: n === 1 ? "1 habit left today" : `${n} habits left today`,
      body: `Still to do: ${listNames(i.habitsLeft)}.`,
      url: "/habits",
    });
  }
  return out;
}

/**
 * The morning briefing: one notification with the day's tasks (overdue and
 * due today, timed ones first), habits and dates coming up, instead of
 * several separate ones. Null on a day with nothing in it.
 */
export function morningBriefing(i: { date: string; tasks: { title: string; due_date: string; due_time: string | null }[]; habitsDue: string[]; life: string[] }): Reminder | null {
  const today = i.tasks.filter((t) => t.due_date === i.date).sort((a, b) => (a.due_time ?? "99").localeCompare(b.due_time ?? "99"));
  const late = i.tasks.filter((t) => t.due_date < i.date);
  if (!today.length && !late.length && !i.habitsDue.length && !i.life.length) return null;
  const clock = (t: string | null) => {
    if (!t) return "";
    const [h, m] = t.split(":").map(Number);
    return ` at ${h % 12 || 12}${m ? `:${String(m).padStart(2, "0")}` : ""}${h < 12 ? "am" : "pm"}`;
  };
  const parts: string[] = [];
  if (today.length) parts.push(`Due: ${listNames(today.map((t) => `${t.title}${clock(t.due_time)}`), 3)}.`);
  if (late.length) parts.push(`${late.length} overdue.`);
  if (i.habitsDue.length) parts.push(`${i.habitsDue.length} ${i.habitsDue.length === 1 ? "habit" : "habits"}: ${listNames(i.habitsDue, 3)}.`);
  if (i.life.length) parts.push(`${listNames(i.life, 2)}.`);
  const n = today.length;
  return {
    kind: "briefing",
    ref: "",
    title: n ? `Your day: ${n} ${n === 1 ? "task" : "tasks"}${i.habitsDue.length ? ` and ${i.habitsDue.length} ${i.habitsDue.length === 1 ? "habit" : "habits"}` : ""}` : i.habitsDue.length ? `Your day: ${i.habitsDue.length} ${i.habitsDue.length === 1 ? "habit" : "habits"}` : "Your day",
    body: parts.join(" "),
    url: "/",
  };
}
