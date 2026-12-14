import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { formatMoney } from "@/lib/calc/finance";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { DeleteAccountForm, ProfileForm, RestoreButton, UsernameForm } from "@/features/settings/settings-client";
import { NotificationsCard } from "@/features/settings/notifications";
import { PasswordForm } from "@/features/settings/password";
import { vapidPublicKey } from "@/lib/push";
import type { Task, Transaction, UserSettings } from "@/lib/types";
import { getPinStatus, pinLockAvailable } from "@/lib/pin-lock";
import { getStreakPlan } from "@/lib/streaks-data";
import { PinSettings } from "@/features/pin/pin-settings";
import { AutoFreezeToggle } from "@/features/streaks/streak-bits";
import { RestoreBackup } from "@/features/backup/restore";
import { ModuleToggles } from "@/features/modules/module-toggles";
import { cleanHidden } from "@/lib/modules";

export const metadata = { title: "Settings · SelfStacker" };

export default async function SettingsPage() {
  const { supabase, user } = await requireUser();
  const cutoff = new Date(Date.now() - 30 * 864e5).toISOString();
  const [profile, { data: settings }, { data: tasks }, { data: txs }, { count: devices }, pin, plan] = await Promise.all([
    getProfile(supabase, user.id),
    supabase.from("user_settings").select("*").maybeSingle(),
    supabase.from("tasks").select("id,title,deleted_at").not("deleted_at", "is", null).gte("deleted_at", cutoff),
    supabase.from("transactions").select("id,amount,type,category,description,deleted_at").not("deleted_at", "is", null).gte("deleted_at", cutoff),
    supabase.from("push_subscriptions").select("id", { count: "exact", head: true }).eq("user_id", user.id),
    getPinStatus(supabase),
    getStreakPlan(supabase, user),
  ]);
  const s = settings as UserSettings | null;
  const deleted = [
    ...((tasks ?? []) as Task[]).map((t) => ({ table: "tasks" as const, id: t.id, label: `Task: ${t.title}`, at: t.deleted_at! })),
    ...((txs ?? []) as Transaction[]).map((t) => ({
      table: "transactions" as const,
      id: t.id,
      label: `${t.type === "transfer" ? "Transfer" : t.category}: ${formatMoney(Number(t.amount), profile.currency)}${t.description ? ` · ${t.description}` : ""}`,
      at: t.deleted_at!,
    })),
  ].sort((a, b) => b.at.localeCompare(a.at));

  return (
    <div className="space-y-5">
      <PageHeader title="Settings" sub={user.email} />

      <Card id="username" className="scroll-mt-20">
        <CardTitle>Username</CardTitle>
        <UsernameForm current={profile.display_name?.trim() || null} />
      </Card>

      <Card>
        <CardTitle>Profile</CardTitle>
        <ProfileForm profile={profile} />
      </Card>

      <Card id="modules" className="scroll-mt-20">
        <CardTitle>Modules</CardTitle>
        <p className="mb-2 text-sm text-muted">Switch off what you don&apos;t use. It leaves the menus, search and Today, and your data stays for when you switch it back on.</p>
        <ModuleToggles hidden={cleanHidden((s as { hidden_modules?: unknown } | null)?.hidden_modules)} />
      </Card>

      <Card id="password" className="scroll-mt-20">
        <CardTitle>Password</CardTitle>
        <PasswordForm />
      </Card>

      <Card>
        <CardTitle>Reminders</CardTitle>
        <NotificationsCard vapidKey={vapidPublicKey()} checkin={s?.checkin_reminder_time ?? null} habits={s?.habit_reminder_time ?? null} life={s ? (s.life_reminder_time ?? null) : "09:00"}
          motivation={s ? (s.motivation_time ?? null) : "08:00"}
          motivation2={s?.motivation2_time ?? null}
          smart={s?.smart_notifications ?? true}
          briefing={!!s?.morning_briefing}
          devices={devices ?? 0} />
      </Card>

      <Card id="privacy-lock" className="scroll-mt-20">
        <CardTitle>Privacy lock</CardTitle>
        <PinSettings enabled={pin.enabled} lockMinutes={pin.enabled ? pin.lockMinutes : 1} pro={plan.pro} available={pinLockAvailable()} />
      </Card>

      <Card id="streaks" className="scroll-mt-20">
        <CardTitle>Streaks</CardTitle>
        <AutoFreezeToggle on={plan.autoFreeze} pro={plan.pro} habitFreezes={plan.habitFreezes} checkinFreezes={plan.checkinFreezes} />
      </Card>

      <Card id="data" className="scroll-mt-20">
        <CardTitle>Your data</CardTitle>
        <p className="mb-3 text-sm text-muted">Download everything you&apos;ve recorded. Your data is yours. Check-ins (CSV) includes your journal; the Markdown file opens in Obsidian, Notion or any text editor.</p>
        <div className="flex flex-wrap gap-2 text-sm">
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=json">Everything (JSON)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=md">Journal, notes, tasks and goals (Markdown)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=daily_entries">Check-ins (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=transactions">Transactions (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=tasks">Tasks (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=habits">Habits (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=habit_logs">Habit log (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=workout_logs">Workouts (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=meals">Meals (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=drinks">Caffeine and alcohol (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=time_entries">Time tracked (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=projects">Projects (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=notes">Notes (CSV)</a>
          <a className="rounded-lg border border-border px-3 py-1.5 hover:bg-surface-2" href="/api/export?format=csv&table=goals">Goals (CSV)</a>
        </div>
        <div className="mt-4 border-t border-border pt-4">
          <p className="mb-2 text-sm font-medium">Backup and restore</p>
          <p className="mb-3 text-sm text-muted">The “Everything (JSON)” file is a full backup. Keep a copy somewhere safe; restoring it adds back anything missing from your account, without changing what&apos;s already here.</p>
          <RestoreBackup />
        </div>
      </Card>

      <Card>
        <CardTitle>Recently deleted</CardTitle>
        {deleted.length === 0 ? (
          <p className="text-sm text-muted">Nothing deleted in the last 30 days.</p>
        ) : (
          <ul className="divide-y divide-border text-sm">
            {deleted.map((d) => (
              <li key={d.id} className="flex items-center justify-between gap-3 py-2">
                <span className="truncate">{d.label}</span>
                <RestoreButton table={d.table} id={d.id} />
              </li>
            ))}
          </ul>
        )}
      </Card>

      <Card className="flex items-center justify-between gap-3">
        <div className="min-w-0 text-sm">
          <div className="font-medium">Signed in</div>
          <div className="truncate text-muted">{user.email}</div>
        </div>
        <form action="/auth/signout" method="post">
          <button className="h-9 rounded-lg border border-border px-3 text-sm font-medium hover:bg-surface-2">Sign out</button>
        </form>
      </Card>

      <Card className="border-bad/40">
        <CardTitle>Delete account</CardTitle>
        <p className="mb-3 text-sm text-muted">
          Permanently removes your account and everything in it: check-ins, journal, habits, health, workouts, tasks, accounts and transactions. Export first if you want a copy.
        </p>
        <DeleteAccountForm />
      </Card>

      <p className="text-center text-xs text-muted">
        <a href="/privacy" className="hover:underline">Privacy policy</a>
      </p>
    </div>
  );
}
