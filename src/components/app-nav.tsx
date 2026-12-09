"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";
import { LayoutGrid, Sun } from "lucide-react";
import { cn } from "./ui";
import { Logo } from "./logo";
import { QuickAdd } from "./quick-add";
import { CommandPalette, type CaptureCtx } from "./command-palette";
import { visibleHrefs } from "@/lib/modules";
import { MOBILE_TOP, NAV } from "./nav-items";
import type { Account } from "@/lib/types";
import type { HabitRef } from "@/lib/quicklog/parse";

const MORE = { href: "/more", label: "More", icon: LayoutGrid };
const SETTINGS = NAV.find((n) => n.href === "/settings")!;
const TOP = [...NAV.filter((n) => MOBILE_TOP.includes(n.href)), MORE, SETTINGS];

function isActive(path: string, href: string) {
  return href === "/" ? path === "/" : path.startsWith(href);
}

/** The area you're in, for the phone's top bar once the page title scrolls away. */
function sectionLabel(path: string) {
  const hit = [...NAV, MORE].filter((n) => isActive(path, n.href)).sort((a, b) => b.href.length - a.href.length)[0];
  return hit?.label ?? "SelfStacker";
}

export function AppNav({
  name,
  accounts,
  today,
  currency,
  habits,
  ai,
  pro = false,
  projects = [],
  hidden = [],
}: {
  name: string;
  accounts: Account[];
  today: string;
  currency: string;
  habits: HabitRef[];
  ai: boolean;
  pro?: boolean;
  projects?: { id: string; name: string }[];
  hidden?: string[];
}) {
  const nav = visibleHrefs(NAV, hidden);
  const top = visibleHrefs(TOP, hidden);
  // The bottom bar: Today, Health, Money and Insights, or the next ones on if some are switched off.
  const bottom = [...new Set(["/", "/health", "/money", "/insights", "/tasks", "/habits", ...nav.map((n) => n.href)])]
    .map((h) => nav.find((n) => n.href === h))
    .filter((n): n is (typeof NAV)[number] => !!n)
    .slice(0, 4);
  const ctx: CaptureCtx = { today, currency, habits, projects, hidden };
  const actualPath = usePathname();
  // The tab you tapped lights up immediately, before the next page arrives.
  const [tapped, setTapped] = useState<string | null>(null);
  useEffect(() => setTapped(null), [actualPath]);
  const path = tapped ?? actualPath;
  const onNav = (href: string) => () => {
    if (href !== actualPath) setTapped(href);
  };
  // On phones the top bar gets a backdrop and the section name once you scroll.
  const [scrolled, setScrolled] = useState(false);
  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 24);
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);
  return (
    <>
      {/* Desktop sidebar */}
      <aside className="fixed inset-y-0 left-0 hidden w-60 flex-col glass-strong border-r px-3 py-5 md:flex print:hidden">
        <Link href="/" className="flex items-center gap-2.5 px-2 pb-6">
          <Logo className="size-8" />
          <span className="min-w-0">
            <span className="block text-base font-semibold leading-tight tracking-tight">SelfStacker</span>
            <span className="block truncate text-xs text-muted">{name}</span>
          </span>
        </Link>
        <div className="space-y-2 px-1 pb-4">
          <QuickAdd accounts={accounts} today={today} currency={currency} habits={habits} ai={ai} pro={pro} variant="sidebar" />
          <CommandPalette variant="sidebar" ctx={ctx} />
        </div>
        <nav className="-mx-1 space-y-0.5 overflow-y-auto px-1">
          {nav.map(({ href, label, icon: Icon }) => (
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

      {/* Mobile top bar: habits, journal, More and settings; the main four are in the bottom bar */}
      <header
        className={cn(
          "fixed inset-x-0 top-0 z-30 border-b pt-[env(safe-area-inset-top)] transition-[background-color,border-color,box-shadow] duration-200 md:hidden print:hidden",
          scrolled ? "glass-strong shadow-[0_1px_8px_rgba(0,0,0,0.04)]" : "border-transparent bg-transparent",
        )}
      >
        <div className="flex h-14 items-center justify-between gap-2 pl-4 pr-2">
          <Link href="/" onClick={onNav("/")} className="flex min-w-0 items-center gap-2">
            <Logo className="size-7" />
            <span key={scrolled ? path : "brand"} className="truncate text-sm font-semibold tracking-tight animate-[step-in_200ms_ease-out]">
              {scrolled ? sectionLabel(path) : "SelfStacker"}
            </span>
          </Link>
          <div className="flex shrink-0 gap-0.5">
            <CommandPalette variant="icon" ctx={ctx} />
            {top.map(({ href, label, icon: Icon }) => (
              <Link
                key={href}
                href={href}
                prefetch
                aria-label={label}
                onClick={onNav(href)}
                className={cn(
                  "flex size-10 items-center justify-center rounded-full",
                  isActive(path, href) ? "bg-accent-soft text-accent" : "text-muted active:bg-surface-2",
                )}
              >
                <Icon className="size-5" />
              </Link>
            ))}
          </div>
        </div>
      </header>

      {/* Mobile bottom bar */}
      <nav className="fixed inset-x-0 bottom-0 z-30 grid grid-cols-5 glass-strong border-t pb-[env(safe-area-inset-bottom)] md:hidden print:hidden">
        {bottom.slice(0, 2).map(({ href, label, icon: Icon }) => (
          <MobileLink key={href} href={href} label={label} active={isActive(path, href)} Icon={Icon} onClick={onNav(href)} />
        ))}
        <div className="flex items-center justify-center">
          <QuickAdd accounts={accounts} today={today} currency={currency} habits={habits} ai={ai} pro={pro} variant="fab" />
        </div>
        {bottom.slice(2, 4).map(({ href, label, icon: Icon }) => (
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
    <Link
      href={href}
      prefetch
      onClick={onClick}
      aria-current={active ? "page" : undefined}
      className={cn("flex flex-col items-center gap-1 pb-1.5 pt-2 text-[11px]", active ? "font-semibold text-accent" : "font-medium text-muted")}
    >
      <span className={cn("flex h-7 w-14 items-center justify-center rounded-full transition-colors duration-200", active && "bg-accent-soft")}>
        <Icon className="size-5" />
      </span>
      {label}
    </Link>
  );
}

