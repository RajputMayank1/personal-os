import Link from "next/link";
import { cn } from "@/components/ui";
import type { LifeAlert } from "@/lib/calc/life";

export function LifeAlerts({ alerts }: { alerts: LifeAlert[] }) {
  return (
    <ul className="space-y-1.5">
      {alerts.map((a) => (
        <li key={a.key}>
          <Link
            href={a.href}
            className="flex items-center gap-2 text-sm hover:underline"
          >
            <span
              className={cn(
                "size-2 shrink-0 rounded-full",
                a.tone === "bad"
                  ? "bg-bad"
                  : a.tone === "warn"
                    ? "bg-orange-500"
                    : "bg-accent",
              )}
              aria-hidden
            />
            {a.text}
          </Link>
        </li>
      ))}
    </ul>
  );
}
