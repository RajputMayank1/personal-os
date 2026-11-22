"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { CalendarDays, LineChart, Settings, Sun, Wallet } from "lucide-react";
import { cn } from "./ui";
import { QuickAdd } from "./quick-add";
import type { Account } from "@/lib/types";

const NAV = [
  { href: "/", label: "Today", icon: Sun },
  { href: "/history", label: "History", icon: CalendarDays },
  { href: "/money", label: "Money", icon: Wallet },
  { href: "/insights", label: "Insights", icon: LineChart },
  { href: "/settings", label: "Settings", icon: Settings },
];

function isActive(path: string, href: string) {
  return href === "/" ? path === "/" : path.startsWith(href);
}

export function AppNav({ name, accounts, today, currency }: { name: string; accounts: Account[]; today: string; currency: string }) {
  const path = usePathname();
  return (
    <>
      {/* Desktop sidebar */}
      <aside className="fixed inset-y-0 left-0 hidden w-60 flex-col border-r border-border bg-surface px-3 py-5 md:flex">
        <div className="px-2 pb-6">
          <div className="text-base font-semibold tracking-tight">Personal OS</div>
          <div className="truncate text-xs text-muted">{name}</div>
        </div>
        <div className="px-1 pb-4">
          <QuickAdd accounts={accounts} today={today} currency={currency} variant="sidebar" />
        </div>
        <nav className="space-y-0.5">
          {NAV.map(({ href, label, icon: Icon }) => (
            <Link
              key={href}
              href={href}
              className={cn(
                "flex items-center gap-2.5 rounded-lg px-2.5 py-2 text-sm transition",
                isActive(path, href) ? "bg-accent-soft font-medium text-accent" : "text-muted hover:bg-surface-2 hover:text-text",
              )}
            >
              <Icon className="size-4" />
              {label}
            </Link>
          ))}
        </nav>
        <form action="/auth/signout" method="post" className="mt-auto px-1">
          <button className="w-full rounded-lg px-2 py-2 text-left text-sm text-muted hover:bg-surface-2">Sign out</button>
        </form>
      </aside>

      {/* Mobile: settings sits top-right; the rest is in the bottom bar */}
      <Link
        href="/settings"
        aria-label="Settings"
        className={cn(
          "fixed right-3 top-3 z-30 rounded-full p-2 md:hidden",
          isActive(path, "/settings") ? "bg-accent-soft text-accent" : "text-muted hover:bg-surface-2",
        )}
      >
        <Settings className="size-5" />
      </Link>

      {/* Mobile bottom bar */}
      <nav className="fixed inset-x-0 bottom-0 z-30 grid grid-cols-5 border-t border-border bg-surface/95 pb-[env(safe-area-inset-bottom)] backdrop-blur md:hidden">
        {NAV.slice(0, 2).map(({ href, label, icon: Icon }) => (
          <MobileLink key={href} href={href} label={label} active={isActive(path, href)} Icon={Icon} />
        ))}
        <div className="flex items-center justify-center">
          <QuickAdd accounts={accounts} today={today} currency={currency} variant="fab" />
        </div>
        {NAV.slice(2, 4).map(({ href, label, icon: Icon }) => (
          <MobileLink key={href} href={href} label={label} active={isActive(path, href)} Icon={Icon} />
        ))}
      </nav>
    </>
  );
}

function MobileLink({ href, label, active, Icon }: { href: string; label: string; active: boolean; Icon: typeof Sun }) {
  return (
    <Link href={href} className={cn("flex flex-col items-center gap-0.5 py-2 text-[11px]", active ? "text-accent" : "text-muted")}>
      <Icon className="size-5" />
      {label}
    </Link>
  );
}
