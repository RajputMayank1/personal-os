import Link from "next/link";
import { ChevronRight } from "lucide-react";
import { NAV } from "@/components/nav-items";
import { PageHeader, cn } from "@/components/ui";

export const metadata = { title: "More · Personal OS" };

// Full class names so Tailwind keeps them. 500 shades read well in light and dark.
const GROUPS = [
  { title: "Every day", tint: "bg-sky-500/12 text-sky-500", hrefs: ["/", "/habits", "/journal", "/trackers", "/history"] },
  { title: "Health and food", tint: "bg-rose-500/12 text-rose-500", hrefs: ["/health", "/food"] },
  { title: "Money", tint: "bg-emerald-500/12 text-emerald-500", hrefs: ["/money"] },
  { title: "Work and growth", tint: "bg-violet-500/12 text-violet-500", hrefs: ["/focus", "/goals", "/learn", "/media"] },
  { title: "Life", tint: "bg-amber-500/12 text-amber-500", hrefs: ["/life", "/family", "/travel", "/stuff"] },
  { title: "Look back", tint: "bg-indigo-500/12 text-indigo-500", hrefs: ["/insights", "/report"] },
];

/** Every area in one place, mainly for phones where the bottom bar only fits four. */
export default function MorePage() {
  const grouped = new Set(GROUPS.flatMap((g) => g.hrefs));
  const rest = NAV.filter((n) => !grouped.has(n.href));
  return (
    <div className="space-y-6">
      <PageHeader title="Everything" sub="Every part of Personal OS" />
      {GROUPS.map((g) => (
        <section key={g.title}>
          <h2 className="mb-2 px-1 text-xs font-semibold uppercase tracking-wider text-muted">{g.title}</h2>
          <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
            {g.hrefs.map((href) => {
              const item = NAV.find((n) => n.href === href);
              if (!item) return null;
              const { label, icon: Icon, blurb } = item;
              return (
                <Link
                  key={href}
                  href={href}
                  prefetch
                  className={cn(
                    "rounded-2xl border border-border bg-surface p-4 shadow-[0_1px_3px_rgba(0,0,0,0.04)] transition hover:bg-surface-2",
                    // A lone item in a group spans the row, so the grid doesn't look broken.
                    g.hrefs.length === 1 && "col-span-2 sm:col-span-1",
                  )}
                >
                  <span className={cn("flex size-9 items-center justify-center rounded-xl", g.tint)}>
                    <Icon className="size-5" />
                  </span>
                  <div className="mt-3 text-sm font-semibold">{label}</div>
                  <div className="mt-0.5 text-xs leading-snug text-muted">{blurb}</div>
                </Link>
              );
            })}
          </div>
        </section>
      ))}
      <div className="divide-y divide-border overflow-hidden rounded-2xl border border-border bg-surface">
        {rest.map(({ href, label, icon: Icon, blurb }) => (
          <Link key={href} href={href} prefetch className="flex items-center gap-3 p-4 transition hover:bg-surface-2">
            <span className="flex size-9 items-center justify-center rounded-xl bg-surface-2 text-muted">
              <Icon className="size-5" />
            </span>
            <span className="min-w-0 flex-1">
              <span className="block text-sm font-semibold">{label}</span>
              <span className="block truncate text-xs text-muted">{blurb}</span>
            </span>
            <ChevronRight className="size-4 text-muted" />
          </Link>
        ))}
      </div>
    </div>
  );
}
