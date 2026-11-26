import { cache } from "react";
import type { SupabaseClient } from "@supabase/supabase-js";
import { inSyllabusOrder, type Exam, type ExamChapter, type ExamSubject, type StudySession } from "@/lib/calc/study";

export const SESSION_COLS = "id,started_at,planned_min,work_min,break_min,intent,exam_id,subject_id,chapter_id,ended_at,status,focus_min,leaves,away_sec,distractions,parked,rating,goal_met";

/** The study session running now, if any. Cached per request, so the layout and pages share one query. */
export const getRunningStudy = cache(async (supabase: SupabaseClient, userId: string) => {
  const { data } = await supabase.from("study_sessions").select(SESSION_COLS).eq("user_id", userId).is("ended_at", null).maybeSingle();
  return (data as StudySession | null) ?? null;
});

/** Exams (not archived) with their subjects and chapters, and sessions since an instant. */
export async function getStudy(supabase: SupabaseClient, userId: string, sinceIso: string) {
  const [{ data: exams }, { data: subjects }, { data: chapters }, { data: sessions }] = await Promise.all([
    supabase.from("exams").select("id,name,template,exam_date,archived,created_at").eq("user_id", userId).eq("archived", false).order("exam_date", { nullsFirst: false }).order("created_at"),
    supabase.from("exam_subjects").select("id,exam_id,name,sort_order").eq("user_id", userId).order("sort_order"),
    supabase.from("exam_chapters").select("id,exam_id,subject_id,name,sort_order,stage,revisions,weak").eq("user_id", userId).order("sort_order"),
    supabase.from("study_sessions").select(SESSION_COLS).eq("user_id", userId).gte("started_at", sinceIso).order("started_at", { ascending: false }),
  ]);
  return {
    exams: (exams ?? []) as Exam[],
    subjects: (subjects ?? []) as ExamSubject[],
    chapters: inSyllabusOrder((chapters ?? []) as ExamChapter[], (subjects ?? []) as ExamSubject[]),
    sessions: (sessions ?? []) as StudySession[],
  };
}

/** One exam with its subjects, chapters and every session linked to it. */
export async function getExam(supabase: SupabaseClient, userId: string, id: string) {
  const { data: exam } = await supabase.from("exams").select("id,name,template,exam_date,archived,created_at").eq("user_id", userId).eq("id", id).maybeSingle();
  if (!exam) return null;
  const [{ data: subjects }, { data: chapters }, { data: sessions }] = await Promise.all([
    supabase.from("exam_subjects").select("id,exam_id,name,sort_order").eq("exam_id", id).order("sort_order"),
    supabase.from("exam_chapters").select("id,exam_id,subject_id,name,sort_order,stage,revisions,weak").eq("exam_id", id).order("sort_order"),
    supabase.from("study_sessions").select(SESSION_COLS).eq("exam_id", id).order("started_at", { ascending: false }),
  ]);
  return {
    exam: exam as Exam,
    subjects: (subjects ?? []) as ExamSubject[],
    chapters: inSyllabusOrder((chapters ?? []) as ExamChapter[], (subjects ?? []) as ExamSubject[]),
    sessions: (sessions ?? []) as StudySession[],
  };
}
