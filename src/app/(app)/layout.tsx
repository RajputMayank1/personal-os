import { AppNav } from "@/components/app-nav";
import { Toaster } from "@/components/toast";
import { NavProgress } from "@/components/nav-progress";
import { InstallHint } from "@/components/install-hint";
import { OfflineBanner } from "@/components/offline";
import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import type { Account } from "@/lib/types";
import type { HabitRef } from "@/lib/quicklog/parse";
import { aiAllowed } from "@/lib/pro";
import { PlayAppFlag } from "@/features/pro/play-app";

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  const { supabase, user } = await requireUser();
  const [profile, { data: accounts }, { data: habits }] = await Promise.all([
    getProfile(supabase, user.id),
    supabase.from("accounts").select("*").order("created_at"),
    supabase.from("habits").select("id,name,kind").eq("archived", false).order("sort_order"),
  ]);
  const today = localToday(profile.timezone);

  return (
    <div className="min-h-dvh">
      <AppNav
        name={profile.display_name ?? user.email ?? ""}
        accounts={(accounts ?? []) as Account[]}
        today={today}
        currency={profile.currency}
        habits={(habits ?? []) as HabitRef[]}
        ai={await aiAllowed(supabase, user)}
      />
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
