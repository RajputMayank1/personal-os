"use client";

import { Button } from "@/components/ui";

export default function AppError({ reset }: { error: Error; reset: () => void }) {
  return (
    <div className="rounded-xl border border-border bg-surface p-6 text-center">
      <p className="font-medium">Something went wrong loading this page.</p>
      <p className="mt-1 text-sm text-muted">Your data is safe. Try again, and if it keeps happening, sign out and back in.</p>
      <Button className="mt-4" onClick={reset}>Try again</Button>
    </div>
  );
}
