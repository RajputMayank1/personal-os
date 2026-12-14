import { AppNav } from "@/components/app-nav";
import { Toaster } from "@/components/toast";
import { NavProgress } from "@/components/nav-progress";
import { DataSync } from "@/components/data-sync";
import { BootSplash } from "@/components/splash";
import { InstallHint } from "@/components/install-hint";
import { OfflineBanner } from "@/components/offline";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import type { Account } from "@/lib/types";
import type { HabitRef } from "@/lib/quicklog/parse";
import { isPro } from "@/lib/pro";
import { aiEnabled } from "@/lib/ai/provider";
import { getPinStatus, isUnlocked, unlockSeconds } from "@/lib/pin-lock";
import { AutoLock, PinLockScreen } from "@/features/pin/pin-lock";
import { PlayAppFlag } from "@/features/pro/play-app";
import { getRunningStudy } from "@/lib/study-data";
import { daysUntil } from "@/lib/calc/study";
import { StudyLock, type LockInfo } from "@/features/study/lock-screen";
import { getHiddenModules } from "@/lib/modules-data";

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  const { supabase, user } = await requireUser();

  // Privacy lock: until the PIN is entered on this device, the app is only the lock screen.
  // Fetched alongside everything else; nothing below reaches the phone while it's locked.
  const pinP = getPinStatus(supabase);
  const dataP = Promise.all([
    getProfile(supabase, user.id),
    getRunningStudy(supabase, user.id),
    supabase.from("accounts").select("*").order("created_at"),
    supabase.from("habits").select("id,name,kind").eq("archived", false).order("sort_order"),
    supabase.from("projects").select("id,name").in("status", ["planning", "active", "paused"]).order("created_at"),
    getHiddenModules(supabase, user.id),
  ]);
  const pin = await pinP;
  if (!(await isUnlocked(user, pin))) {
    return (
      <div className="min-h-dvh">
        <PinLockScreen length={pin.length} email={user.email ?? ""} justSignedIn={!!user.signedInAt && user.signedInAt > Date.now() / 1000 - 600} />
        <Toaster />
      </div>
    );
  }

  const [profile, study, { data: accounts }, { data: habits }, { data: projects }, hidden] = await dataP;
  const today = localToday(profile.timezone);

  // Extreme study mode: while a session runs, the whole app is this one screen.
  if (study) {
    const [{ data: exam }, { data: subject }, { data: chapter }] = await Promise.all([
      study.exam_id ? supabase.from("exams").select("name,exam_date").eq("id", study.exam_id).maybeSingle() : Promise.resolve({ data: null }),
      study.subject_id ? supabase.from("exam_subjects").select("name").eq("id", study.subject_id).maybeSingle() : Promise.resolve({ data: null }),
      study.chapter_id ? supabase.from("exam_chapters").select("name,stage").eq("id", study.chapter_id).maybeSingle() : Promise.resolve({ data: null }),
    ]);
    const info: LockInfo = {
      title: chapter ? `${subject ? `${subject.name}: ` : ""}${chapter.name}` : (subject?.name ?? study.intent ?? "Deep study"),
      examName: exam?.name ?? null,
      daysLeft: exam?.exam_date ? daysUntil(exam.exam_date, today) : null,
      chapter: chapter ? { name: chapter.name, stage: chapter.stage } : null,
    };
    return (
      <div className="min-h-dvh">
        <StudyLock key={study.id} session={study} info={info} />
        <Toaster />
      </div>
    );
  }

  return (
    <div className="min-h-dvh">
      <AppNav
        name={profile.display_name ?? user.email ?? ""}
        accounts={(accounts ?? []) as Account[]}
        today={today}
        currency={profile.currency}
        habits={(habits ?? []) as HabitRef[]}
        ai={aiEnabled()}
        pro={await isPro(supabase, user)}
        projects={(projects ?? []) as { id: string; name: string }[]}
        hidden={hidden}
      />
      {pin.enabled && <AutoLock lockMinutes={pin.lockMinutes} renewMs={Math.min(30_000, (unlockSeconds(pin.lockMinutes) - 25) * 1000)} />}
      {/* DataSync first: its effect starts fetching every screen before the splash starts waiting on them. */}
      <DataSync />
      <BootSplash />
      <PlayAppFlag />
      <OfflineBanner />
      <NavProgress />
      <Toaster />
      <div className="md:pl-60 print:pl-0">
        <main className="mx-auto max-w-5xl px-4 pb-28 pt-[calc(3.5rem+env(safe-area-inset-top))] md:px-8 md:pb-12 md:pt-8">
          <InstallHint />
          {children}
        </main>
      </div>
    </div>
  );
}
