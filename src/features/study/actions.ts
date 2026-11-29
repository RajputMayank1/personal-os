"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { deleteFailed, done, doneFresh, fail, optDate, saveFailed } from "@/lib/action-helpers";
import { chapterLines, focusMinutes, parseSyllabus } from "@/lib/calc/study";
import { templateByKey } from "@/lib/study/templates";
import { stopTimer } from "@/features/focus/actions";
import type { ActionResult } from "@/lib/types";

type Created = ActionResult | { ok: true; message?: string; id: string };

// ------------------------------------------------------------ sessions
const startSchema = z
  .object({
    planned_min: z.number().int().min(5, "At least 5 minutes").max(600, "Up to 10 hours"),
    work_min: z.number().int().min(10).max(180).nullable(),
    break_min: z.number().int().min(1).max(60).nullable(),
    intent: z.string().trim().max(140).transform((s) => s || null),
    chapter_id: z.string().uuid().nullable(),
    subject_id: z.string().uuid().nullable(),
    exam_id: z.string().uuid().nullable(),
  })
  .refine((s) => (s.work_min == null) === (s.break_min == null), "Pick a focus and a break length");

/** Starts an extreme study session. Stops any plain timer first, since the session counts as deep work itself. */
export async function startStudy(input: z.input<typeof startSchema>): Promise<ActionResult> {
  const parsed = startSchema.safeParse(input);
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const p = parsed.data;
  let { exam_id, subject_id } = p;
  if (p.chapter_id) {
    const { data } = await supabase.from("exam_chapters").select("exam_id,subject_id").eq("id", p.chapter_id).eq("user_id", user.id).maybeSingle();
    if (!data) return { ok: false, error: "That chapter is gone" };
    ({ exam_id, subject_id } = data);
  } else if (subject_id) {
    const { data } = await supabase.from("exam_subjects").select("exam_id").eq("id", subject_id).eq("user_id", user.id).maybeSingle();
    if (!data) return { ok: false, error: "That subject is gone" };
    exam_id = data.exam_id;
  }
  const { data: open } = await supabase.from("time_entries").select("id").eq("user_id", user.id).is("ended_at", null).maybeSingle();
  if (open) await stopTimer(open.id);
  const { error } = await supabase.from("study_sessions").insert({ ...p, exam_id, subject_id, user_id: user.id, started_at: new Date().toISOString() });
  if (error) return error.code === "23505" ? { ok: false, error: "A study session is already running" } : saveFailed;
  // The whole app turns into the lock screen, so send it back with the answer.
  return doneFresh();
}

async function running(id: string) {
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("study_sessions").select("leaves,away_sec,distractions,parked").eq("id", id).eq("user_id", user.id).is("ended_at", null).maybeSingle();
  return { supabase, user, row: data as { leaves: number; away_sec: number; distractions: number; parked: string | null } | null };
}

/** Records time spent outside the app during a session. No page refresh, so the timer keeps running smoothly. */
export async function recordAway(id: string, seconds: number): Promise<ActionResult> {
  const { supabase, user, row } = await running(id);
  if (!row) return { ok: true };
  const sec = Math.max(0, Math.min(86400, Math.round(seconds)));
  const { error } = await supabase
    .from("study_sessions")
    .update({ leaves: Math.min(999, row.leaves + 1), away_sec: Math.min(86400, row.away_sec + sec) })
    .eq("id", id)
    .eq("user_id", user.id);
  return error ? saveFailed : { ok: true };
}

/** "I got distracted": an honest tap, counted for the session. An optional thought is parked to deal with later. */
export async function markDistracted(id: string, thought?: string): Promise<ActionResult> {
  const { supabase, user, row } = await running(id);
  if (!row) return { ok: true };
  const text = (thought ?? "").trim().slice(0, 200);
  const parked = text ? [row.parked, text].filter(Boolean).join("\n").slice(-2000) : row.parked;
  const { error } = await supabase
    .from("study_sessions")
    .update({ distractions: Math.min(999, row.distractions + (text ? 0 : 1)), parked })
    .eq("id", id)
    .eq("user_id", user.id);
  return error ? saveFailed : { ok: true };
}

const finishSchema = z.object({
  id: z.string().uuid(),
  early: z.boolean(),
  rating: z.number().int().min(1).max(5).nullable(),
  goal_met: z.boolean().nullable(),
  stage: z.number().int().min(1).max(3).nullable(),
});

/**
 * Ends a session: "done" once the planned time is up, "early" if you gave up.
 * Focus time (breaks left out) is added to Focus as deep work, and the chapter
 * moves on if you say how far you got.
 */
export async function finishStudy(input: z.input<typeof finishSchema>): Promise<ActionResult> {
  const parsed = finishSchema.safeParse(input);
  if (!parsed.success) return fail(parsed.error);
  const p = parsed.data;
  const { supabase, user } = await requireUser();
  const { data } = await supabase
    .from("study_sessions")
    .select("started_at,planned_min,work_min,break_min,intent,chapter_id,subject_id")
    .eq("id", p.id)
    .eq("user_id", user.id)
    .is("ended_at", null)
    .maybeSingle();
  if (!data) return doneFresh();
  const start = new Date(data.started_at).getTime();
  const plannedEnd = start + data.planned_min * 60_000;
  const timeUp = Date.now() >= plannedEnd - 5_000;
  const end = Math.min(Date.now(), plannedEnd);
  const focus = focusMinutes((end - start) / 60_000, data);
  const early = p.early && !timeUp;
  const { error } = await supabase
    .from("study_sessions")
    .update({ ended_at: new Date(end).toISOString(), status: early ? "early" : "done", focus_min: focus, rating: p.rating, goal_met: p.goal_met })
    .eq("id", p.id)
    .eq("user_id", user.id);
  if (error) return saveFailed;

  let label = data.intent ?? "Study";
  if (data.chapter_id) {
    const { data: ch } = await supabase.from("exam_chapters").select("name,stage,revisions").eq("id", data.chapter_id).maybeSingle();
    if (ch) {
      label = ch.name;
      if (p.stage) {
        const again = p.stage === 3 && ch.stage === 3;
        await supabase
          .from("exam_chapters")
          .update({ stage: Math.max(ch.stage, p.stage), revisions: again ? Math.min(99, ch.revisions + 1) : ch.revisions, updated_at: new Date().toISOString() })
          .eq("id", data.chapter_id)
          .eq("user_id", user.id);
      }
    }
  } else if (data.subject_id) {
    const { data: s } = await supabase.from("exam_subjects").select("name").eq("id", data.subject_id).maybeSingle();
    if (s) label = s.name;
  }
  if (focus >= 1) {
    await supabase.from("time_entries").insert({
      user_id: user.id,
      label: label.slice(0, 60),
      started_at: new Date(start).toISOString(),
      ended_at: new Date(start + focus * 60_000).toISOString(),
      deep: true,
      note: "Extreme study session (breaks left out)",
    });
  }
  return doneFresh(early ? `Ended early: ${focus} min of focus` : `Session done: ${focus} min of focus`);
}

// ------------------------------------------------------------ exams
const examSchema = z.object({
  name: z.string().trim().min(1, "Name the exam").max(80),
  exam_date: optDate,
});

async function createExam(name: string, template: string | null, date: string | null, subjects: { name: string; chapters: string[] }[]): Promise<Created> {
  if (!subjects.length) return { ok: false, error: "Add at least one subject" };
  if (subjects.length > 30) return { ok: false, error: "Up to 30 subjects" };
  if (subjects.reduce((s, x) => s + x.chapters.length, 0) > 600) return { ok: false, error: "Up to 600 chapters" };
  const { supabase } = await requireUser();
  const { data, error } = await supabase.rpc("create_exam", { p_name: name, p_template: template, p_date: date, p_subjects: subjects });
  if (error || !data) return saveFailed;
  return { ok: true, message: `Added ${name}`, id: data as string };
}

/** Adds an exam from a built-in template. */
export async function addExamFromTemplate(key: string, date: string | null): Promise<Created> {
  const t = templateByKey(key);
  if (!t) return { ok: false, error: "Pick an exam" };
  const d = optDate.safeParse(date ?? "");
  return createExam(t.name, t.key, d.success ? d.data : null, t.subjects);
}

/** Your own exam: subjects end with ":", chapters go on the lines under them. */
export async function addCustomExam(_prev: ActionResult | null, fd: FormData): Promise<Created> {
  const parsed = examSchema.extend({ syllabus: z.string().max(20000, "That's too long") }).safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const subjects = parseSyllabus(parsed.data.syllabus);
  return createExam(parsed.data.name, null, parsed.data.exam_date, subjects);
}

export async function saveExam(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = examSchema.extend({ id: z.string().uuid() }).safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("exams").update({ name: parsed.data.name, exam_date: parsed.data.exam_date }).eq("id", parsed.data.id).eq("user_id", user.id);
  return error ? saveFailed : done("Saved");
}

export async function deleteExam(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("exams").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : doneFresh("Deleted");
}

// ------------------------------------------------------------ subjects and chapters
export async function addSubject(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = z.object({ exam_id: z.string().uuid(), name: z.string().trim().min(1, "Name the subject").max(60) }).safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const { count } = await supabase.from("exam_subjects").select("id", { count: "exact", head: true }).eq("exam_id", parsed.data.exam_id).eq("user_id", user.id);
  if ((count ?? 0) >= 30) return { ok: false, error: "Up to 30 subjects" };
  const { error } = await supabase.from("exam_subjects").insert({ ...parsed.data, user_id: user.id, sort_order: count ?? 0 });
  return error ? saveFailed : done(`Added ${parsed.data.name}`);
}

export async function deleteSubject(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("exam_subjects").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

/** Adds chapters to a subject, one per line. */
export async function addChapters(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = z.object({ subject_id: z.string().uuid(), names: z.string().max(10000) }).safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const names = chapterLines(parsed.data.names);
  if (!names.length) return { ok: false, error: "Type a chapter name" };
  const { supabase, user } = await requireUser();
  const { data: sub } = await supabase.from("exam_subjects").select("exam_id").eq("id", parsed.data.subject_id).eq("user_id", user.id).maybeSingle();
  if (!sub) return { ok: false, error: "That subject is gone" };
  const { data: last } = await supabase.from("exam_chapters").select("sort_order").eq("subject_id", parsed.data.subject_id).order("sort_order", { ascending: false }).limit(1).maybeSingle();
  const from = (last?.sort_order ?? -1) + 1;
  const { error } = await supabase
    .from("exam_chapters")
    .insert(names.slice(0, 200).map((name, i) => ({ user_id: user.id, exam_id: sub.exam_id, subject_id: parsed.data.subject_id, name, sort_order: from + i })));
  return error ? saveFailed : done(names.length === 1 ? `Added ${names[0]}` : `Added ${names.length} chapters`);
}

export async function setChapterStage(id: string, stage: number): Promise<ActionResult> {
  const s = z.number().int().min(0).max(3).safeParse(stage);
  if (!s.success) return { ok: false, error: "Pick a stage" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("exam_chapters").update({ stage: s.data, updated_at: new Date().toISOString() }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

/** One more revision of a chapter (and marks it revised). */
export async function addRevision(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { data } = await supabase.from("exam_chapters").select("revisions").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!data) return done();
  const { error } = await supabase
    .from("exam_chapters")
    .update({ stage: 3, revisions: Math.min(99, data.revisions + 1), updated_at: new Date().toISOString() })
    .eq("id", id)
    .eq("user_id", user.id);
  return error ? saveFailed : done(`Revision ${Math.min(99, data.revisions + 1)} logged`);
}

export async function setChapterWeak(id: string, weak: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("exam_chapters").update({ weak }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function deleteChapter(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("exam_chapters").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}
