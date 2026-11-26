"use server";

import { z } from "zod";
import { isPro } from "@/lib/pro";
import { PRO_PITCH } from "@/lib/pro-plan";
import { requireUser } from "@/lib/supabase/server";
import { cleanCode } from "@/lib/calc/family";
import { deleteFailed, done, fail, optDate, optText, saveFailed } from "@/lib/action-helpers";
import type { ActionResult } from "@/lib/types";

const nameField = z.string().trim().min(1, "Add your name").max(40, "Keep your name under 40 characters");

/** The database explains why joining failed in plain words; pass those on, nothing else. */
const FRIENDLY = ["You are already in a household", "No household has that code", "That household is full", "Only the owner"];
function rpcError(message: string | undefined): ActionResult {
  const hit = FRIENDLY.find((f) => message?.startsWith(f));
  return { ok: false, error: hit ? message!.replace(/\.$/, "") + "." : "Something went wrong. Please try again." };
}

export async function createHousehold(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = z
    .object({ name: z.string().trim().min(1, "Name your household").max(60, "Keep the name under 60 characters"), display_name: nameField })
    .safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  if (!(await isPro(supabase, user))) return { ok: false, error: PRO_PITCH.family };
  const { error } = await supabase.rpc("create_household", { p_name: parsed.data.name, p_display_name: parsed.data.display_name });
  return error ? rpcError(error.message) : done(`Created ${parsed.data.name}`);
}

export async function joinHousehold(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = z
    .object({ code: z.string().transform(cleanCode).pipe(z.string().length(10, "Invite codes are 10 letters and numbers")), display_name: nameField })
    .safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase } = await requireUser();
  const { error } = await supabase.rpc("join_household", { p_code: parsed.data.code, p_display_name: parsed.data.display_name });
  return error ? rpcError(error.message) : done("You're in");
}

export async function leaveHousehold(): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.rpc("leave_household");
  return error ? rpcError(error.message) : done("You left the household");
}

export async function removeMember(userId: string): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.rpc("remove_household_member", { p_user: userId });
  return error ? rpcError(error.message) : done("Removed");
}

export async function resetCode(): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.rpc("reset_household_code");
  return error ? rpcError(error.message) : done("New invite code made. The old one no longer works.");
}

export async function renameHousehold(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = z.object({ name: z.string().trim().min(1, "Name your household").max(60) }).safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase } = await requireUser();
  const { data, error } = await supabase.from("households").update({ name: parsed.data.name }).not("id", "is", null).select("id");
  if (error || !data?.length) return { ok: false, error: "Only the owner can rename the household." };
  return done("Renamed");
}

export async function renameMe(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = z.object({ display_name: nameField }).safeParse(Object.fromEntries(fd));
  if (!parsed.success) return fail(parsed.error);
  const { supabase, user } = await requireUser();
  const { error } = await supabase.from("household_members").update({ display_name: parsed.data.display_name }).eq("user_id", user.id);
  return error ? saveFailed : done("Saved");
}

const itemSchema = z.object({
  kind: z.enum(["grocery", "todo"]),
  title: z.string().trim().min(1, "Type something to add").max(120, "Keep it under 120 characters"),
  quantity: optText(30),
  due_on: optDate,
  assigned_to: z.union([z.literal("").transform(() => null), z.uuid()]),
});

export async function addHouseItem(_prev: ActionResult | null, fd: FormData): Promise<ActionResult> {
  const parsed = itemSchema.safeParse({ quantity: "", due_on: "", assigned_to: "", ...Object.fromEntries(fd) });
  if (!parsed.success) return fail(parsed.error);
  const { supabase } = await requireUser();
  const { data: hid } = await supabase.rpc("my_household");
  if (!hid) return { ok: false, error: "Join or create a household first." };
  const { error } = await supabase.from("household_items").insert({ ...parsed.data, household_id: hid });
  return error ? saveFailed : done();
}

export async function toggleHouseItem(id: string, isDone: boolean): Promise<ActionResult> {
  const { supabase, user } = await requireUser();
  const { error } = await supabase
    .from("household_items")
    .update(isDone ? { done_at: new Date().toISOString(), done_by: user.id } : { done_at: null, done_by: null })
    .eq("id", id);
  return error ? saveFailed : done();
}

export async function assignHouseItem(id: string, userId: string | null): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("household_items").update({ assigned_to: userId }).eq("id", id);
  return error ? saveFailed : done();
}

export async function deleteHouseItem(id: string): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("household_items").delete().eq("id", id);
  return error ? deleteFailed : done();
}

export async function clearDoneHouseItems(kind: "grocery" | "todo"): Promise<ActionResult> {
  const { supabase } = await requireUser();
  const { error } = await supabase.from("household_items").delete().eq("kind", kind).not("done_at", "is", null);
  return error ? deleteFailed : done("Cleared");
}
