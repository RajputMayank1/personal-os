"use server";

import { z } from "zod";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { deleteFailed, done, fail, optDate, optInt, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const today = async () => {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  return { supabase, user, today: localToday(profile.timezone) };
};

// ------------------------------------------------------------ books
const bookSchema = z.object({
  title: z.string().trim().min(1, "Add the title").max(150),
  author: optText(100),
  total_pages: optInt(1, 20000),
  status: z.enum(["want", "reading", "finished", "dropped"]),
  notes: optText(2000),
});

export async function saveBook(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = bookSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user, today: t } = await today();
  const id = String(fd.get("id") ?? "");
  const b = parsed.data;
  if (id) {
    const { data: cur } = await supabase.from("books").select("current_page,status,started_on,finished_on").eq("id", id).eq("user_id", user.id).maybeSingle();
    if (!cur) return { ok: false, error: "Not found" };
    const current_page = b.total_pages ? Math.min(cur.current_page, b.total_pages) : cur.current_page;
    const { error } = await supabase
      .from("books")
      .update({
        ...b,
        current_page: b.status === "finished" && b.total_pages ? b.total_pages : current_page,
        started_on: cur.started_on ?? (b.status === "reading" ? t : null),
        finished_on: b.status === "finished" ? (cur.finished_on ?? t) : null,
      })
      .eq("id", id)
      .eq("user_id", user.id);
    return error ? saveFailed : done("Saved");
  }
  const { error } = await supabase.from("books").insert({
    ...b,
    user_id: user.id,
    started_on: b.status === "reading" || b.status === "finished" ? t : null,
    finished_on: b.status === "finished" ? t : null,
    current_page: b.status === "finished" && b.total_pages ? b.total_pages : 0,
  });
  return error ? saveFailed : done(`Added “${b.title}”`);
}

/** "I'm on page 120": logs the pages read since last time, and finishes the book at the last page. */
export async function setBookPage(id: string, page: number): Promise<ActionResult> {
  if (!Number.isInteger(page) || page < 0 || page > 20000) return { ok: false, error: "Enter a page number" };
  const { supabase, user, today: t } = await today();
  const { data: b } = await supabase.from("books").select("current_page,total_pages,status,started_on,title").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!b) return { ok: false, error: "Not found" };
  const p = b.total_pages ? Math.min(page, b.total_pages) : page;
  const read = p - b.current_page;
  const finished = b.total_pages != null && p >= b.total_pages;
  const { error } = await supabase
    .from("books")
    .update({ current_page: p, status: finished ? "finished" : "reading", started_on: b.started_on ?? t, finished_on: finished ? t : null })
    .eq("id", id)
    .eq("user_id", user.id);
  if (error) return saveFailed;
  if (read > 0) await supabase.from("reading_logs").insert({ user_id: user.id, book_id: id, log_date: t, pages: Math.min(read, 5000) });
  return done(finished ? `Finished “${b.title}” 🎉` : read > 0 ? `${read} ${read === 1 ? "page" : "pages"} read` : "Saved");
}

export async function rateBook(id: string, rating: number | null): Promise<ActionResult> {
  if (rating !== null && !(Number.isInteger(rating) && rating >= 1 && rating <= 5)) return { ok: false, error: "Pick 1 to 5 stars" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("books").update({ rating }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function startBook(id: string): Promise<ActionResult> {
  const { supabase, user, today: t } = await today();
  const { error } = await supabase.from("books").update({ status: "reading", started_on: t }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done("Happy reading");
}

export async function deleteBook(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("books").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

// ------------------------------------------------------------ courses
const courseSchema = z.object({
  title: z.string().trim().min(1, "Add the course name").max(150),
  provider: optText(60),
  total_lessons: optInt(1, 2000),
  target_date: optDate,
});

export async function saveCourse(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = courseSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  const { error } = id ? await supabase.from("courses").update(parsed.data).eq("id", id).eq("user_id", user.id) : await supabase.from("courses").insert({ ...parsed.data, user_id: user.id });
  if (error) return error.code === "23514" ? { ok: false, error: "That's fewer lessons than you've done" } : saveFailed;
  return done(id ? "Saved" : `Added “${parsed.data.title}”`);
}

export async function stepCourse(id: string, delta: 1 | -1): Promise<ActionResult> {
  const { supabase, user, today: t } = await today();
  const { data: c } = await supabase.from("courses").select("done_lessons,total_lessons,title").eq("id", id).eq("user_id", user.id).maybeSingle();
  if (!c) return { ok: false, error: "Not found" };
  const n = Math.max(0, Math.min(c.total_lessons ?? 2000, c.done_lessons + delta));
  const finished = c.total_lessons != null && n >= c.total_lessons;
  const { error } = await supabase.from("courses").update({ done_lessons: n, status: finished ? "finished" : "active", finished_on: finished ? t : null }).eq("id", id).eq("user_id", user.id);
  if (error) return saveFailed;
  return done(finished && delta > 0 ? `Finished “${c.title}” 🎓` : undefined);
}

export async function setCourseStatus(id: string, status: "active" | "finished" | "dropped"): Promise<ActionResult> {
  const { supabase, user, today: t } = await today();
  const { error } = await supabase.from("courses").update({ status, finished_on: status === "finished" ? t : null }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done();
}

export async function deleteCourse(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("courses").delete().eq("id", id).eq("user_id", user.id);
  return error ? deleteFailed : done("Deleted");
}

// ------------------------------------------------------------ skills
const skillSchema = z.object({
  name: z.string().trim().min(1, "Name the skill").max(60),
  level: z.coerce.number().int().min(1).max(10),
  target_level: optInt(1, 10),
  note: optText(300),
});

export async function saveSkill(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = skillSchema.safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const id = String(fd.get("id") ?? "");
  const { error } = id ? await supabase.from("skills").update(parsed.data).eq("id", id).eq("user_id", user.id) : await supabase.from("skills").insert({ ...parsed.data, user_id: user.id });
  return error ? saveFailed : done(id ? "Saved" : `Added “${parsed.data.name}”`);
}

export async function setSkillLevel(id: string, level: number): Promise<ActionResult> {
  if (!Number.isInteger(level) || level < 1 || level > 10) return { ok: false, error: "Levels go from 1 to 10" };
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("skills").update({ level }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done(`Level ${level}`);
}

export async function logPractice(id: string, minutes: number): Promise<ActionResult> {
  if (!Number.isInteger(minutes) || minutes < 1 || minutes > 1440) return { ok: false, error: "Enter the minutes" };
  const { supabase, user, today: t } = await today();
  const { error } = await supabase.from("skill_practice").insert({ user_id: user.id, skill_id: id, practiced_on: t, minutes });
  return error ? saveFailed : done(`${minutes} min of practice logged`);
}

export async function archiveSkill(id: string): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("skills").update({ archived: true }).eq("id", id).eq("user_id", user.id);
  return error ? saveFailed : done("Put away");
}
