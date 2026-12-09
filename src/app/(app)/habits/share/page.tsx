import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getHabitProperties, getHabits } from "@/lib/habits-data";
import { PageHeader } from "@/components/ui";
import { ShareSetup } from "@/features/habits/sheet/share-setup";

export const metadata = { title: "Share your habits · SelfStacker" };

export default async function ShareHabitsPage() {
  const { supabase, user } = await requireUser();
  const [{ habits }, props] = await Promise.all([getHabits(supabase, user.id, "9999-01-01"), getHabitProperties(supabase, user.id)]);
  return (
    <div className="space-y-4">
      <Link href="/habits/sheet" className="inline-flex items-center gap-1 text-sm text-muted hover:text-text">
        <ArrowLeft className="size-4" /> Habit sheet
      </Link>
      <PageHeader title="Share your setup" sub="Turn your habits into a template a friend can add in one tap. Only the setup is shared, never your ticks, streaks or notes." />
      <ShareSetup habits={habits.filter((h) => !h.archived)} props={props} />
    </div>
  );
}
