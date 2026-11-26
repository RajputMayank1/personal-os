import Link from "next/link";
import { NAV } from "@/components/nav-items";
import { PageHeader } from "@/components/ui";

export const metadata = { title: "More · Personal OS" };

/** Every area in one place, mainly for phones where the bottom bar only fits four. */
export default function MorePage() {
  return (
    <div className="space-y-5">
      <PageHeader title="Everything" sub="Every part of Personal OS" />
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
        {NAV.map(({ href, label, icon: Icon, blurb }) => (
          <Link key={href} href={href} prefetch className="rounded-xl border border-border bg-surface p-4 transition hover:bg-surface-2">
            <Icon className="size-5 text-accent" />
            <div className="mt-2 text-sm font-semibold">{label}</div>
            <div className="mt-0.5 text-xs text-muted">{blurb}</div>
          </Link>
        ))}
      </div>
    </div>
  );
}
