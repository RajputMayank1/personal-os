"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";
import { BookOpen, CalendarClock, CalendarDays, HeartPulse, LineChart, ListChecks, Repeat, Settings, Sun, Wallet } from "lucide-react";
import { cn } from "./ui";
import { QuickAdd } from "./quick-add";
import type { Account } from "@/lib/types";
import type { HabitRef } from "@/lib/quicklog/parse";

const NAV = [
  { href: "/", label: "Today", icon: Sun },
  { href: "/health", label: "Health", icon: HeartPulse },
  { href: "/money", label: "Money", icon: Wallet },
  { href: "/insights", label: "Insights", icon: LineChart },
  { href: "/habits", label: "Habits", icon: Repeat },
  { href: "/trackers", label: "Trackers", icon: ListChecks },
  { href: "/journal", label: "Journal", icon: BookOpen },
  { href: "/history", label: "History", icon: CalendarDays },
  { href: "/life", label: "Life", icon: CalendarClock },
  { href: "/settings", label: "Settings", icon: Settings },
];

function isActive(path: string, href: string) {
  return href === "/" ? path === "/" : path.startsWith(href);
}

export function AppNav({
  name,
  accounts,
  today,
  currency,
  habits,
  ai,
}: {
  name: string;
  accounts: Account[];
  today: string;
  currency: string;
  habits: HabitRef[];
  ai: boolean;
}) {
  const actualPath = usePathname();
  // The tab you tapped lights up immediately, before the next page arrives.
  const [tapped, setTapped] = useState<string | null>(null);
  useEffect(() => setTapped(null), [actualPath]);
  const path = tapped ?? actualPath;
  const loading = tapped !== null && tapped !== actualPath;
  const onNav = (href: string) => () => {
    if (href !== actualPath) setTapped(href);
  };
  return (
    <>
      {loading && (
        <div aria-hidden className="fixed inset-x-0 top-0 z-50 h-0.5 overflow-hidden bg-accent/20">
          <div className="h-full w-1/3 animate-[navbar_1s_ease-in-out_infinite] bg-accent" />
        </div>
      )}
      {/* Desktop sidebar */}
      <aside className="fixed inset-y-0 left-0 hidden w-60 flex-col border-r border-border bg-surface px-3 py-5 md:flex">
        <div className="px-2 pb-6">
          <div className="text-base font-semibold tracking-tight">Personal OS</div>
          <div className="truncate text-xs text-muted">{name}</div>
        </div>
        <div className="px-1 pb-4">
          <QuickAdd accounts={accounts} today={today} currency={currency} habits={habits} ai={ai} variant="sidebar" />
        </div>
        <nav className="space-y-0.5">
          {NAV.map(({ href, label, icon: Icon }) => (
            <Link
              key={href}
              href={href}
              prefetch
              onClick={onNav(href)}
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

      {/* Mobile: habits, journal, history and settings sit top-right; the rest is in the bottom bar */}
      <div className="absolute right-2 top-[calc(0.5rem+env(safe-area-inset-top))] z-30 flex gap-1 md:hidden">
        {NAV.slice(4).map(({ href, label, icon: Icon }) => (
          <Link
            key={href}
            href={href}
            prefetch
            aria-label={label}
            onClick={onNav(href)}
            className={cn("rounded-full p-2", isActive(path, href) ? "bg-accent-soft text-accent" : "text-muted hover:bg-surface-2")}
          >
            <Icon className="size-5" />
          </Link>
        ))}
      </div>

      {/* Mobile bottom bar */}
      <nav className="fixed inset-x-0 bottom-0 z-30 grid grid-cols-5 border-t border-border bg-surface/95 pb-[env(safe-area-inset-bottom)] backdrop-blur md:hidden">
        {[NAV[0], NAV[1]].map(({ href, label, icon: Icon }) => (
          <MobileLink key={href} href={href} label={label} active={isActive(path, href)} Icon={Icon} onClick={onNav(href)} />
        ))}
        <div className="flex items-center justify-center">
          <QuickAdd accounts={accounts} today={today} currency={currency} habits={habits} ai={ai} variant="fab" />
        </div>
        {[NAV[2], NAV[3]].map(({ href, label, icon: Icon }) => (
          <MobileLink key={href} href={href} label={label} active={isActive(path, href)} Icon={Icon} onClick={onNav(href)} />
        ))}
      </nav>
    </>
  );
}

function MobileLink({
  href,
  label,
  active,
  Icon,
  onClick,
}: {
  href: string;
  label: string;
  active: boolean;
  Icon: typeof Sun;
  onClick: () => void;
}) {
  return (
    <Link href={href} prefetch onClick={onClick} className={cn("flex flex-col items-center gap-0.5 py-2 text-[11px]", active ? "text-accent" : "text-muted")}>
      <Icon className="size-5" />
      {label}
    </Link>
  );
}

