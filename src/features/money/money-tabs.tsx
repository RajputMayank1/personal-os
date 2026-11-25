"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { cn } from "@/components/ui";

const TABS = [
  { href: "/money", label: "Overview" },
  { href: "/money/budgets", label: "Budgets" },
  { href: "/money/recurring", label: "Recurring" },
];

export function MoneyTabs() {
  const path = usePathname();
  return (
    <nav className="mb-5 flex gap-1 rounded-lg bg-surface-2 p-1 text-sm sm:inline-flex">
      {TABS.map((t) => (
        <Link
          key={t.href}
          href={t.href}
          className={cn(
            "flex-1 rounded-md px-3 py-1.5 text-center",
            path === t.href ? "bg-surface font-medium shadow-sm" : "text-muted hover:text-text",
          )}
        >
          {t.label}
        </Link>
      ))}
    </nav>
  );
}
