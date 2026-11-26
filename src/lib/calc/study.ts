/** Exam prep and extreme study sessions: pure helpers, unit tested. */
import { localDate } from "./productivity";

export interface Exam {
  id: string;
  name: string;
  template: string | null;
  exam_date: string | null;
  archived: boolean;
  created_at: string;
}

export interface ExamSubject {
  id: string;
  exam_id: string;
  name: string;
  sort_order: number;
}

export interface ExamChapter {
  id: string;
  exam_id: string;
  subject_id: string;
  name: string;
  sort_order: number;
  stage: number;
  revisions: number;
  weak: boolean;
}

export interface StudySession {
  id: string;
  started_at: string;
  planned_min: number;
  work_min: number | null;
  break_min: number | null;
  intent: string | null;
  exam_id: string | null;
  subject_id: string | null;
  chapter_id: string | null;
  ended_at: string | null;
  status: "running" | "done" | "early";
  focus_min: number | null;
  leaves: number;
  away_sec: number;
  distractions: number;
  parked: string | null;
  rating: number | null;
  goal_met: boolean | null;
}

export const STAGES = [
  { label: "Not started", short: "To do" },
  { label: "Studied", short: "Studied" },
  { label: "Practised", short: "Practised" },
  { label: "Revised", short: "Revised" },
] as const;

/** How far through a list of chapters you are, 0 to 1. Each chapter counts studied, practised and revised as a third each. */
export function progress(chapters: Pick<ExamChapter, "stage">[]): number {
  if (!chapters.length) return 0;
  return chapters.reduce((s, c) => s + c.stage, 0) / (chapters.length * 3);
}

/** Whole days from today until a date (negative once it has passed). */
export function daysUntil(date: string, today: string): number {
  return Math.round((Date.parse(`${date}T00:00:00Z`) - Date.parse(`${today}T00:00:00Z`)) / 86_400_000);
}

/**
 * What it takes to be done in time: steps left (each stage of each chapter is
 * a step) spread over the days left. Null without a date or once it's passed.
 */
export function pace(chapters: Pick<ExamChapter, "stage">[], examDate: string | null, today: string) {
  if (!examDate) return null;
  const days = daysUntil(examDate, today);
  if (days <= 0) return null;
  const stepsLeft = chapters.reduce((s, c) => s + (3 - c.stage), 0);
  const chaptersLeft = chapters.filter((c) => c.stage < 3).length;
  return { days, stepsLeft, chaptersLeft, perDay: stepsLeft / days, perWeek: (stepsLeft / days) * 7 };
}

/**
 * The chapter to study next: weak chapters first, then the least done, keeping
 * the syllabus order (the order of the list given). Skips chapters already revised.
 */
export function nextChapter<T extends Pick<ExamChapter, "stage" | "weak">>(chapters: T[]): T | null {
  const open = chapters.filter((c) => c.stage < 3);
  if (!open.length) return null;
  return [...open].sort((a, b) => Number(b.weak) - Number(a.weak) || a.stage - b.stage)[0];
}

export type Phase = { kind: "focus" | "break"; round: number; rounds: number; left: number; totalLeft: number } | { kind: "done"; totalLeft: 0 };

/**
 * Where a session is at `elapsed` seconds: focusing or on a break (Pomodoro
 * rounds of work + break), with seconds left in this part and in the whole
 * session. A session without breaks is one long focus round.
 */
export function phaseAt(elapsed: number, s: Pick<StudySession, "planned_min" | "work_min" | "break_min">): Phase {
  const total = s.planned_min * 60;
  const totalLeft = Math.max(0, total - elapsed);
  if (totalLeft <= 0) return { kind: "done", totalLeft: 0 };
  if (!s.work_min || !s.break_min) return { kind: "focus", round: 1, rounds: 1, left: totalLeft, totalLeft };
  const work = s.work_min * 60;
  const cycle = work + s.break_min * 60;
  const rounds = Math.ceil(total / cycle);
  const round = Math.floor(elapsed / cycle) + 1;
  const into = elapsed - (round - 1) * cycle;
  if (into < work) return { kind: "focus", round, rounds, left: Math.min(work - into, totalLeft), totalLeft };
  return { kind: "break", round, rounds, left: Math.min(cycle - into, totalLeft), totalLeft };
}

/** Minutes spent focusing (breaks left out) in the first `elapsedMin` minutes of a session. */
export function focusMinutes(elapsedMin: number, s: Pick<StudySession, "planned_min" | "work_min" | "break_min">): number {
  const m = Math.max(0, Math.min(elapsedMin, s.planned_min));
  if (!s.work_min || !s.break_min) return Math.floor(m);
  const cycle = s.work_min + s.break_min;
  const full = Math.floor(m / cycle);
  return Math.floor(full * s.work_min + Math.min(m - full * cycle, s.work_min));
}

/** Focus minutes per local day for a run of dates. */
export function studyByDay(sessions: Pick<StudySession, "started_at" | "focus_min">[], dates: string[], timeZone: string) {
  const by = new Map(dates.map((d) => [d, 0]));
  for (const s of sessions) {
    const d = localDate(s.started_at, timeZone);
    if (by.has(d)) by.set(d, by.get(d)! + (s.focus_min ?? 0));
  }
  return dates.map((date) => ({ date, value: by.get(date)! }));
}

/** Days in a row (ending today, or yesterday if today has nothing yet) with a full study session. */
export function studyStreak(sessions: Pick<StudySession, "started_at" | "status">[], today: string, timeZone: string, addDays: (d: string, n: number) => string): number {
  const days = new Set(sessions.filter((s) => s.status === "done").map((s) => localDate(s.started_at, timeZone)));
  let d = days.has(today) ? today : addDays(today, -1);
  let n = 0;
  while (days.has(d)) {
    n++;
    d = addDays(d, -1);
  }
  return n;
}

/** Chapters in syllabus order: by subject, then by their place in the subject. */
export function inSyllabusOrder<T extends Pick<ExamChapter, "subject_id" | "sort_order">>(chapters: T[], subjects: Pick<ExamSubject, "id" | "sort_order">[]): T[] {
  const at = new Map(subjects.map((s) => [s.id, s.sort_order]));
  return [...chapters].sort((a, b) => (at.get(a.subject_id) ?? 0) - (at.get(b.subject_id) ?? 0) || a.sort_order - b.sort_order);
}

/** Totals for a set of finished sessions. */
export function sessionStats(sessions: Pick<StudySession, "status" | "focus_min" | "leaves" | "distractions" | "rating">[]) {
  const ended = sessions.filter((s) => s.status !== "running");
  const done = ended.filter((s) => s.status === "done").length;
  const rated = ended.filter((s) => s.rating != null);
  return {
    sessions: ended.length,
    done,
    early: ended.length - done,
    completion: ended.length ? done / ended.length : null,
    minutes: ended.reduce((s, x) => s + (x.focus_min ?? 0), 0),
    leavesPer: ended.length ? ended.reduce((s, x) => s + x.leaves, 0) / ended.length : null,
    distractionsPer: ended.length ? ended.reduce((s, x) => s + x.distractions, 0) / ended.length : null,
    rating: rated.length ? rated.reduce((s, x) => s + x.rating!, 0) / rated.length : null,
  };
}

/** Focus minutes per chapter, for "time spent" on each one. */
export function minutesByChapter(sessions: Pick<StudySession, "chapter_id" | "focus_min">[]) {
  const by = new Map<string, number>();
  for (const s of sessions) if (s.chapter_id) by.set(s.chapter_id, (by.get(s.chapter_id) ?? 0) + (s.focus_min ?? 0));
  return by;
}

/** One name per line, without list markers like "- ", "• " or "3. " (but keeping "3D Geometry"). */
export function chapterLines(text: string): string[] {
  return text
    .split(/\r?\n/)
    .map((l) => l.trim().replace(/^([-*•]\s*|\d{1,3}[.)]\s+)/, "").trim().slice(0, 120))
    .filter(Boolean);
}

/** Turns the custom builder's text into subjects: a line ending in ":" starts a subject, other lines are its chapters. */
export function parseSyllabus(text: string): { name: string; chapters: string[] }[] {
  const out: { name: string; chapters: string[] }[] = [];
  for (const line of chapterLines(text)) {
    if (line.endsWith(":")) out.push({ name: line.slice(0, -1).trim().slice(0, 60), chapters: [] });
    else {
      if (!out.length) out.push({ name: "General", chapters: [] });
      out[out.length - 1].chapters.push(line);
    }
  }
  return out.filter((s) => s.name);
}
