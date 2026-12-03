import Link from "next/link";
import { ArrowLeft, ChevronRight } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { getHabits } from "@/lib/habits-data";
import { addDays, localToday } from "@/lib/calc/dates";
import { CATEGORIES, colorOf } from "@/lib/habits/templates";
import { cn, PageHeader } from "@/components/ui";
import { TemplateRow } from "@/features/habits/library";
import { HowHabitsWork } from "@/features/habits/how-it-works";

export const metadata = { title: "Habit ideas · Personal OS" };

export default async function ExplorePage({ searchParams }: { searchParams: Promise<{ c?: string }> }) {
  const { c: picked } = await searchParams;
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const { habits } = await getHabits(supabase, user.id, addDays(today, -1));
  const have = new Set(habits.filter((h) => !h.archived).map((h) => h.name.toLowerCase()));
  const cat = CATEGORIES.find((c) => c.id === picked);

  if (cat) {
    const col = colorOf(cat.color);
    return (
      <div className="space-y-5">
        <Link href="/habits/explore" className="inline-flex items-center gap-1 text-sm text-muted hover:text-text">
          <ArrowLeft className="size-4" /> All ideas
        </Link>
        <header className={cn("flex items-center gap-3 rounded-2xl p-4", col.soft)}>
          <span className="text-4xl" aria-hidden>
            {cat.emoji}
          </span>
          <div>
            <h1 className="text-2xl font-bold tracking-tight">{cat.title}</h1>
            <p className="text-sm text-muted">{cat.tagline}</p>
          </div>
        </header>
        <p className="text-sm text-muted">Tap Add and it shows up on Today, ready to tick off. Change the days, time or goal any time from the habit&apos;s menu.</p>
        <ul className="space-y-2">
          {cat.templates.map((t) => (
            <TemplateRow key={t.id} t={t} color={cat.color} today={today} added={have.has(t.name.toLowerCase())} currency={profile.currency} />
          ))}
        </ul>
      </div>
    );
  }

  return (
    <div className="space-y-5">
      <Link href="/habits" className="inline-flex items-center gap-1 text-sm text-muted hover:text-text">
        <ArrowLeft className="size-4" /> Habits
      </Link>
      <PageHeader title="Habit ideas" sub="Ready-made habits to start with. Each one shows how to set a habit up: which days, what time and a small daily goal." />
      {habits.length === 0 && <HowHabitsWork />}
      <ul className="grid gap-3 sm:grid-cols-2">
        {CATEGORIES.map((c) => {
          const col = colorOf(c.color);
          return (
            <li key={c.id}>
              <Link href={`/habits/explore?c=${c.id}`} className={cn("flex items-center gap-3 rounded-2xl border p-4 transition hover:-translate-y-0.5 hover:shadow-md", col.soft, col.border)}>
                <span className="flex size-12 shrink-0 items-center justify-center rounded-full bg-surface/80 text-2xl" aria-hidden>
                  {c.emoji}
                </span>
                <span className="min-w-0 flex-1">
                  <span className="block font-semibold">{c.title}</span>
                  <span className="block text-sm text-muted">{c.tagline}</span>
                </span>
                <span className={cn("flex size-8 items-center justify-center rounded-full bg-surface/80", col.text)}>
                  <ChevronRight className="size-4" />
                </span>
              </Link>
            </li>
          );
        })}
      </ul>
      <Link href="/habits/import" className="flex items-center justify-between rounded-2xl border border-dashed border-border p-4 text-sm">
        <span>
          <b>Got a template from a friend?</b> <span className="text-muted">Paste their link or code to add their habits.</span>
        </span>
        <span className="ml-3 shrink-0 text-accent">Add it</span>
      </Link>
    </div>
  );
}
