/** Quick notes (Keep-style): pure helpers, unit tested. */

export type NoteColor = "default" | "red" | "orange" | "yellow" | "green" | "teal" | "blue" | "purple" | "pink" | "gray";
export interface NoteItem {
  text: string;
  done: boolean;
}
export interface Note {
  id: string;
  title: string | null;
  body: string | null;
  items: NoteItem[] | null;
  color: NoteColor;
  pinned: boolean;
  archived: boolean;
  labels: string[];
  project_id: string | null;
  created_at: string;
  updated_at: string;
}

// Full class names so Tailwind keeps them. Tints sit over the frosted glass
// and read well in light and dark.
export const NOTE_COLORS: { id: NoteColor; label: string; card: string; swatch: string }[] = [
  { id: "default", label: "No colour", card: "", swatch: "bg-surface" },
  { id: "red", label: "Red", card: "bg-rose-400/20 border-rose-400/40", swatch: "bg-rose-400" },
  { id: "orange", label: "Orange", card: "bg-orange-400/20 border-orange-400/40", swatch: "bg-orange-400" },
  { id: "yellow", label: "Yellow", card: "bg-amber-300/25 border-amber-400/40", swatch: "bg-amber-300" },
  { id: "green", label: "Green", card: "bg-emerald-400/20 border-emerald-400/40", swatch: "bg-emerald-400" },
  { id: "teal", label: "Teal", card: "bg-teal-400/20 border-teal-400/40", swatch: "bg-teal-400" },
  { id: "blue", label: "Blue", card: "bg-sky-400/20 border-sky-400/40", swatch: "bg-sky-400" },
  { id: "purple", label: "Purple", card: "bg-violet-400/20 border-violet-400/40", swatch: "bg-violet-400" },
  { id: "pink", label: "Pink", card: "bg-pink-400/20 border-pink-400/40", swatch: "bg-pink-400" },
  { id: "gray", label: "Grey", card: "bg-zinc-400/20 border-zinc-400/40", swatch: "bg-zinc-400" },
];
export const noteColor = (id: string) => NOTE_COLORS.find((c) => c.id === id) ?? NOTE_COLORS[0];

/** "work, ideas ,Work" → ["work", "ideas"]: trimmed, no duplicates (ignoring case), at most 10. */
export function parseLabels(text: string): string[] {
  const out: string[] = [];
  for (const raw of text.split(",")) {
    const l = raw.trim().replace(/^#/, "").slice(0, 30);
    if (l && !out.some((o) => o.toLowerCase() === l.toLowerCase())) out.push(l);
  }
  return out.slice(0, 10);
}

/** Every label in use, most used first. */
export function allLabels(notes: Pick<Note, "labels">[]): string[] {
  const count = new Map<string, number>();
  for (const n of notes) for (const l of n.labels) count.set(l, (count.get(l) ?? 0) + 1);
  return [...count.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])).map(([l]) => l);
}

/** Notes matching a search (title, text, checklist items and labels) and an optional label. */
export function filterNotes<T extends Pick<Note, "title" | "body" | "items" | "labels">>(notes: T[], query: string, label?: string | null): T[] {
  const q = query.trim().toLowerCase();
  return notes.filter((n) => {
    if (label && !n.labels.includes(label)) return false;
    if (!q) return true;
    const hay = [n.title ?? "", n.body ?? "", ...(n.items ?? []).map((i) => i.text), ...n.labels].join("\n").toLowerCase();
    return q.split(/\s+/).every((w) => hay.includes(w));
  });
}

/** Text to checklist: one item per line, "- [x] done" and "- item" both understood. */
export function textToItems(text: string): NoteItem[] {
  return text
    .split("\n")
    .map((line) => {
      const m = line.match(/^\s*(?:[-*•]\s*)?(?:\[( |x|X)\]\s*)?(.*)$/)!;
      return { text: m[2].trim().slice(0, 200), done: !!m[1] && m[1] !== " " };
    })
    .filter((i) => i.text)
    .slice(0, 200);
}

/** Checklist back to plain lines, for switching a note out of checklist mode. */
export function itemsToText(items: NoteItem[]): string {
  return items.map((i) => i.text).join("\n");
}

/** A note with nothing in it is not worth saving. */
export function isEmptyNote(n: Pick<Note, "title" | "body" | "items">): boolean {
  return !n.title?.trim() && !n.body?.trim() && !(n.items ?? []).some((i) => i.text.trim());
}
