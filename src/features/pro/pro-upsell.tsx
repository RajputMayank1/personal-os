import Link from "next/link";
import { Sparkles } from "lucide-react";
import { PRO_PITCH, type ProFeature } from "@/lib/pro-plan";

/** Shown in place of a Pro feature for people on the free plan. */
export function ProUpsell({ feature, children }: { feature: ProFeature; children?: React.ReactNode }) {
  return (
    <section className="flex flex-col items-center rounded-2xl border border-dashed border-accent/40 bg-accent-soft/40 px-4 py-7 text-center">
      <span className="mb-2 flex size-10 items-center justify-center rounded-full bg-accent-soft text-accent">
        <Sparkles className="size-5" />
      </span>
      <p className="text-sm font-semibold">{PRO_PITCH[feature]}</p>
      {children && <div className="mt-1 max-w-md text-sm text-muted">{children}</div>}
      <Link href="/pro" className="mt-3 inline-flex h-9 items-center rounded-lg bg-accent px-3.5 text-sm font-medium text-on-accent shadow-sm hover:opacity-90">
        See Pro
      </Link>
    </section>
  );
}
