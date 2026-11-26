"use client";

import { CloudOff } from "lucide-react";
import { Button } from "@/components/ui";

export default function AppError({ reset }: { error: Error; reset: () => void }) {
  return (
    <div className="flex flex-col items-center rounded-2xl border border-border bg-surface px-6 py-10 text-center">
      <span className="flex size-12 items-center justify-center rounded-full bg-warn/15 text-warn">
        <CloudOff className="size-6" />
      </span>
      <p className="mt-3 font-semibold">Something went wrong loading this page.</p>
      <p className="mt-1 max-w-sm text-sm text-muted">Your data is safe. Try again, and if it keeps happening, sign out and back in.</p>
      <Button className="mt-5" onClick={reset}>Try again</Button>
    </div>
  );
}
