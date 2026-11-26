"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { cn } from "@/components/ui";

const TABS = [
  { href: "/money", label: "Overview" },
  { href: "/money/budgets", label: "Budgets" },
  { href: "/money/recurring", label: "Recurring" },
  { href: "/money/savings", label: "Savings & debt" },
  { href: "/money/net-worth", label: "Net worth" },
];

export function MoneyTabs() {
  const path = usePathname();
  return (
    <nav className="-mx-4 mb-5 no-scrollbar overflow-x-auto px-4 sm:mx-0 sm:px-0">
      <div className="flex w-max min-w-full gap-1 rounded-lg bg-surface-2 p-1 text-sm sm:inline-flex sm:min-w-0">
      {TABS.map((t) => (
        <Link
          key={t.href}
          href={t.href}
          className={cn(
            "flex-1 whitespace-nowrap rounded-md px-3 py-1.5 text-center",
            path === t.href ? "bg-surface font-medium shadow-sm" : "text-muted hover:text-text",
          )}
        >
          {t.label}
        </Link>
      ))}
      </div>
    </nav>
  );
}
