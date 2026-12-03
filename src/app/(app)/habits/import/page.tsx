import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getHabits } from "@/lib/habits-data";
import { localToday } from "@/lib/calc/dates";
import { PageHeader } from "@/components/ui";
import { ImportSetup } from "@/features/habits/sheet/import-setup";

export const metadata = { title: "Add a habit template · Personal OS" };

export default async function ImportHabitsPage({ searchParams }: { searchParams: Promise<{ code?: string }> }) {
  const { code } = await searchParams;
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const { habits } = await getHabits(supabase, user.id, "9999-01-01");
  return (
    <div className="space-y-4">
      <Link href="/habits" className="inline-flex items-center gap-1 text-sm text-muted hover:text-text">
        <ArrowLeft className="size-4" /> Habits
      </Link>
      <PageHeader title="Add a habit template" sub="Someone shared their habit setup with you. Check it over, untick anything you don't want, and add the rest." />
      <ImportSetup today={localToday(profile.timezone)} have={habits.filter((h) => !h.archived).map((h) => h.name.toLowerCase())} initialCode={typeof code === "string" ? code.slice(0, 12000) : ""} />
    </div>
  );
}
