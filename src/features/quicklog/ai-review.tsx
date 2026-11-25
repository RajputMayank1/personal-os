"use client";

import { useState, useTransition } from "react";
import { Sparkles } from "lucide-react";
import { Button, Card, CardTitle } from "@/components/ui";
import { FormMessage } from "@/components/form-bits";
import type { ActionResult } from "@/lib/types";
import { writeAiReview } from "./review-actions";

/** The AI-written summary, when AI is set up. */
export function AiReview({ end, enabled, saved }: { end: string; enabled: boolean; saved: string | null }) {
  const [pending, start] = useTransition();
  const [state, setState] = useState<ActionResult | null>(null);
  if (!enabled && !saved) return null;
  const write = () =>
    start(async () => {
      const r = await writeAiReview(end).catch(() => ({ ok: false as const, error: "Couldn't reach the AI. Please try again." }));
      setState(r.ok ? null : r);
    });
  return (
    <Card className="border-accent/40">
      <CardTitle
        action={
          enabled && saved ? (
            <button type="button" onClick={write} disabled={pending} className="text-xs text-accent disabled:opacity-50">
              {pending ? "Writing…" : "Rewrite"}
            </button>
          ) : null
        }
      >
        <span className="inline-flex items-center gap-1.5">
          <Sparkles className="size-4 text-accent" /> Your week, in words
        </span>
      </CardTitle>
      {saved ? (
        <div className="space-y-3 text-sm leading-relaxed">
          {saved.split(/\n\s*\n/).map((p, i) => (
            <p key={i}>{p}</p>
          ))}
          <p className="text-xs text-muted">Written by AI from your numbers only; your journal isn&apos;t shared.</p>
        </div>
      ) : (
        <div className="space-y-2">
          <p className="text-sm text-muted">Get a short, friendly summary of your week, written from your numbers. Your journal isn&apos;t shared.</p>
          <Button onClick={write} disabled={pending}>
            <Sparkles className="size-4" /> {pending ? "Writing…" : "Write my review"}
          </Button>
        </div>
      )}
      <FormMessage state={state} />
    </Card>
  );
}
