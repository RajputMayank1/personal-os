/**
 * Your writing as one Markdown file: journal (newest first), notes with their
 * labels and checklists, open tasks by project, and goals with key results.
 * Opens in Obsidian, Notion or any text editor. Pure, unit tested.
 */

type Entry = { entry_date: string; mood: number | null; energy: number | null; stress: number | null; top_focus?: string | null; went_well: string | null; grateful_for: string | null; could_improve?: string | null; note: string | null };
type Note = { title: string | null; body: string | null; items: { text: string; done: boolean }[] | null; labels: string[] | null; archived: boolean; updated_at: string };
type Task = { title: string; status: string; priority: number; due_date: string | null; due_time?: string | null; project_id: string | null; parent_id: string | null; tags?: string[] | null; completed_at: string | null };
type Project = { id: string; name: string; status: string; area?: string | null };
type Goal = { id: string; title: string; why: string | null; area: string; target_date: string | null; status: string };
type KR = { goal_id: string; title: string; start_value: number | string; current_value: number | string; target_value: number | string; unit: string | null };

const line = (s: string | null | undefined) => (s ?? "").replace(/\r\n/g, "\n").trim();
const PRIORITY: Record<number, string> = { 1: " !high", 2: "", 3: " !low", 4: " !someday" };

export function toMarkdown(d: { name: string; exportedAt: string; entries: Entry[]; notes: Note[]; tasks: Task[]; projects: Project[]; goals: Goal[]; krs: KR[] }): string {
  const out: string[] = [`# SelfStacker export`, ``, `${d.name ? `${d.name} · ` : ""}exported ${d.exportedAt.slice(0, 10)}`, ``];

  // Goals
  if (d.goals.length) {
    out.push(`## Goals`, ``);
    for (const g of d.goals) {
      out.push(`### ${g.title}${g.status !== "active" ? ` (${g.status})` : ""}`, ``);
      const meta = [`Area: ${g.area}`, g.target_date ? `By: ${g.target_date}` : null].filter(Boolean).join(" · ");
      out.push(meta);
      if (line(g.why)) out.push(``, `> ${line(g.why)}`);
      const krs = d.krs.filter((k) => k.goal_id === g.id);
      if (krs.length) {
        out.push(``);
        for (const k of krs) out.push(`- ${k.title}: ${Number(k.current_value)}${k.unit ? ` ${k.unit}` : ""} (from ${Number(k.start_value)} to ${Number(k.target_value)})`);
      }
      out.push(``);
    }
  }

  // Tasks: open first, grouped by project; the inbox is tasks without one.
  const open = d.tasks.filter((t) => t.status !== "completed" && t.status !== "cancelled");
  if (open.length) {
    out.push(`## Open tasks`, ``);
    const byProject = new Map<string | null, Task[]>();
    for (const t of open) byProject.set(t.project_id, [...(byProject.get(t.project_id) ?? []), t]);
    const names = new Map(d.projects.map((p) => [p.id, p.name]));
    const keys = [...byProject.keys()].sort((a, b) => (a === null ? -1 : b === null ? 1 : (names.get(a) ?? "").localeCompare(names.get(b) ?? "")));
    for (const k of keys) {
      out.push(`### ${k === null ? "Inbox" : (names.get(k) ?? "Project")}`, ``);
      for (const t of byProject.get(k)!) {
        const due = t.due_date ? ` (due ${t.due_date}${t.due_time ? ` ${t.due_time.slice(0, 5)}` : ""})` : "";
        const tags = (t.tags ?? []).map((x) => ` #${x}`).join("");
        out.push(`${t.parent_id ? "  " : ""}- [ ] ${t.title}${due}${PRIORITY[t.priority] ?? ""}${tags}`);
      }
      out.push(``);
    }
  }

  // Notes
  const notes = d.notes.filter((n) => !n.archived);
  if (notes.length) {
    out.push(`## Notes`, ``);
    for (const n of notes) {
      out.push(`### ${line(n.title) || "Untitled note"}`, ``);
      if (n.labels?.length) out.push(n.labels.map((l) => `#${l.replace(/\s+/g, "-")}`).join(" "), ``);
      if (line(n.body)) out.push(line(n.body), ``);
      if (n.items?.length) {
        for (const i of n.items) out.push(`- [${i.done ? "x" : " "}] ${i.text}`);
        out.push(``);
      }
    }
  }

  // Journal
  const days = [...d.entries].filter((e) => line(e.went_well) || line(e.grateful_for) || line(e.could_improve) || line(e.note) || line(e.top_focus) || e.mood).sort((a, b) => b.entry_date.localeCompare(a.entry_date));
  if (days.length) {
    out.push(`## Journal`, ``);
    for (const e of days) {
      out.push(`### ${e.entry_date}`, ``);
      const scores = [e.mood ? `Mood ${e.mood}/5` : null, e.energy ? `Energy ${e.energy}/5` : null, e.stress ? `Stress ${e.stress}/5` : null].filter(Boolean).join(" · ");
      if (scores) out.push(scores, ``);
      const part = (label: string, v: string | null | undefined) => {
        if (line(v)) out.push(`**${label}**`, ``, line(v), ``);
      };
      part("What went well", e.went_well);
      part("Grateful for", e.grateful_for);
      part("Do differently", e.could_improve);
      part("Focus for tomorrow", e.top_focus);
      part("Notes", e.note);
    }
  }

  return out.join("\n").replace(/\n{3,}/g, "\n\n").trimEnd() + "\n";
}
