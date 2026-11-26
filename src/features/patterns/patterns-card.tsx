import Link from "next/link";
import { FlaskConical } from "lucide-react";
import { Card, CardTitle, cn } from "@/components/ui";
import { STRENGTH_LABEL, type Finding } from "@/lib/calc/patterns";

const MIN_DAYS = 14;

function testHref(f: Finding) {
  if (!f.test) return null;
  const q = new URLSearchParams({ title: f.test.title, change: f.test.change, metric: f.test.metric });
  return `/experiments?${q}#new`;
}

function Row({ f }: { f: Finding }) {
  const href = testHref(f);
  return (
    <li className="flex gap-3 py-2.5">
      <span className={cn("mt-1.5 size-2 shrink-0 rounded-full", f.good ? "bg-good" : "bg-orange-500")} aria-hidden />
      <div className="min-w-0 flex-1">
        <p className="text-sm">{f.text}</p>
        <p className="mt-0.5 text-xs text-muted">
          {STRENGTH_LABEL[f.strength]} · {f.nA} days with, {f.nB} without
          {href && (
            <>
              {" · "}
              <Link href={href} className="text-accent">
                Test it
              </Link>
            </>
          )}
        </p>
      </div>
    </li>
  );
}

/** Plain-language patterns across trackers, with how sure we are. */
export function PatternsCard({ findings, checkins, days }: { findings: Finding[]; checkins: number; days: number }) {
  const sure = findings.filter((f) => f.strength !== "hint").slice(0, 6);
  const hints = findings.filter((f) => f.strength === "hint").slice(0, 6);
  return (
    <Card>
      <CardTitle
        action={
          <Link href="/experiments" className="inline-flex items-center gap-1 text-xs text-accent">
            <FlaskConical className="size-3.5" /> Experiments
          </Link>
        }
      >
        Patterns
      </CardTitle>
      {checkins < MIN_DAYS ? (
        <p className="text-sm text-muted">
          Patterns show up after about two weeks of check-ins. You have {checkins} of {MIN_DAYS} so far in the last {days} days.
        </p>
      ) : sure.length === 0 ? (
        <p className="text-sm text-muted">No clear patterns yet. That&apos;s normal early on; they get easier to spot the more days you log.</p>
      ) : (
        <ul className="divide-y divide-border">
          {sure.map((f) => (
            <Row key={f.id} f={f} />
          ))}
        </ul>
      )}
      {hints.length > 0 && (
        <details className="mt-2">
          <summary className="cursor-pointer text-sm text-muted">Early hints ({hints.length})</summary>
          <ul className="divide-y divide-border">
            {hints.map((f) => (
              <Row key={f.id} f={f} />
            ))}
          </ul>
        </details>
      )}
      <p className="mt-3 text-xs text-muted">
        From your last {days} days. A pattern means two things tend to move together, not that one causes the other; an experiment is the way to find
        out. Want to check something like late coffee? Add it as a{" "}
        <Link href="/trackers" className="text-accent">
          tracker
        </Link>{" "}
        or a habit, and it will be compared here.
      </p>
    </Card>
  );
}
