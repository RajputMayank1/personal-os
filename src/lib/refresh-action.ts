"use server";

import { revalidatePath } from "next/cache";

/**
 * Re-renders the screen you're on with fresh data. Saves no longer do this
 * themselves (so they answer straight away); the app calls this right after,
 * in the background. See components/data-sync.tsx.
 */
export async function refreshData(): Promise<{ ok: true }> {
  revalidatePath("/", "layout");
  return { ok: true };
}
