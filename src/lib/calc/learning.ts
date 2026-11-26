/** Books, courses, skills and media: pure helpers, unit tested. */
import type { Factor } from "./patterns";

export type BookStatus = "want" | "reading" | "finished" | "dropped";
export interface Book {
  id: string;
  title: string;
  author: string | null;
  total_pages: number | null;
  current_page: number;
  status: BookStatus;
  rating: number | null;
  started_on: string | null;
  finished_on: string | null;
  notes: string | null;
}
export interface ReadingLog {
  book_id: string;
  log_date: string;
  pages: number;
}
export interface Course {
  id: string;
  title: string;
  provider: string | null;
  total_lessons: number | null;
  done_lessons: number;
  status: "active" | "finished" | "dropped";
  target_date: string | null;
  finished_on: string | null;
}
export interface Skill {
  id: string;
  name: string;
  level: number;
  target_level: number | null;
  note: string | null;
  archived: boolean;
}
export interface Practice {
  skill_id: string;
  practiced_on: string;
  minutes: number;
}

export type MediaKind = "movie" | "show" | "game" | "podcast" | "anime" | "other";
export type MediaStatus = "want" | "in_progress" | "done" | "dropped";
export const MEDIA_KINDS: { id: MediaKind; label: string; emoji: string; doing: string }[] = [
  { id: "movie", label: "Movie", emoji: "🎬", doing: "Watching" },
  { id: "show", label: "Show", emoji: "📺", doing: "Watching" },
  { id: "anime", label: "Anime", emoji: "🍥", doing: "Watching" },
  { id: "game", label: "Game", emoji: "🎮", doing: "Playing" },
  { id: "podcast", label: "Podcast", emoji: "🎧", doing: "Listening" },
  { id: "other", label: "Other", emoji: "✨", doing: "In progress" },
];
export const MEDIA_STATUS: { id: MediaStatus; label: string }[] = [
  { id: "want", label: "Want to" },
  { id: "in_progress", label: "In progress" },
  { id: "done", label: "Done" },
  { id: "dropped", label: "Dropped" },
];
export interface MediaItem {
  id: string;
  kind: MediaKind;
  title: string;
  status: MediaStatus;
  rating: number | null;
  progress: string | null;
  platform: string | null;
  finished_on: string | null;
  notes: string | null;
}

export const SKILL_LEVELS = ["", "Just starting", "Beginner", "Beginner", "Getting there", "Intermediate", "Intermediate", "Good", "Advanced", "Advanced", "Expert"];

/** Share of a book read (null if the page count is unknown). */
export function bookProgress(b: Pick<Book, "current_page" | "total_pages" | "status">): number | null {
  if (b.status === "finished") return 1;
  if (!b.total_pages) return null;
  return Math.min(1, b.current_page / b.total_pages);
}

/** Pages read per day for a run of dates. */
export function pagesByDay(logs: ReadingLog[], dates: string[]): { date: string; value: number | null }[] {
  const by = new Map<string, number>();
  for (const l of logs) by.set(l.log_date, (by.get(l.log_date) ?? 0) + l.pages);
  return dates.map((date) => ({ date, value: by.get(date) ?? null }));
}

/** Days in a row with some reading, counting back from today (or yesterday, if today isn't logged yet). */
export function readingStreak(logs: { log_date: string }[], today: string, addDays: (d: string, n: number) => string): number {
  const days = new Set(logs.map((l) => l.log_date));
  let d = days.has(today) ? today : addDays(today, -1);
  let n = 0;
  while (days.has(d)) {
    n++;
    d = addDays(d, -1);
  }
  return n;
}

/** At your recent pace, about how many days to finish a book (null if unknown). */
export function daysToFinish(b: Book, logs: ReadingLog[], today: string, addDays: (d: string, n: number) => string): number | null {
  if (!b.total_pages || b.status !== "reading") return null;
  const from = addDays(today, -13);
  const pages = logs.filter((l) => l.log_date >= from && l.log_date <= today).reduce((s, l) => s + l.pages, 0);
  if (!pages) return null;
  const perDay = pages / 14;
  return Math.ceil((b.total_pages - b.current_page) / perDay);
}

/** Minutes of practice per skill in the last N days. */
export function practiceMinutes(practice: Practice[], since: string): Map<string, number> {
  const by = new Map<string, number>();
  for (const p of practice) if (p.practiced_on >= since) by.set(p.skill_id, (by.get(p.skill_id) ?? 0) + p.minutes);
  return by;
}

/** Days you read as a Patterns factor, from the first day you logged reading. */
export function readingFactor(logs: ReadingLog[], today: string): Factor | null {
  if (!logs.length) return null;
  const days = new Set(logs.map((l) => l.log_date));
  const first = [...days].sort()[0];
  return {
    id: "reading",
    day: "on days you read",
    night: "on nights after you read",
    excludes: [],
    on: (d) => (d < first || d > today ? null : days.has(d)),
    test: { title: "Read every day", change: "Read at least 10 pages a day" },
  };
}
