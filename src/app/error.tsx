"use client";

import { useEffect } from "react";
import { reportError } from "@/lib/monitoring/report";
import { CloudOff } from "lucide-react";
import { Button } from "@/components/ui";

/**
 * When the app itself can't open (the server didn't answer in time, or the
 * sign-in check couldn't be reached), show a way back in instead of a blank
 * or endless loading screen. Errors inside a screen use (app)/error.tsx.
 */
export default function RootError({ error }: { error: Error }) {
  useEffect(() => {
    reportError(error);
  }, [error]);
  return (
    <main className="flex min-h-dvh flex-col items-center justify-center px-6 text-center">
      <span className="flex size-12 items-center justify-center rounded-full bg-warn/15 text-warn">
        <CloudOff className="size-6" />
      </span>
      <p className="mt-3 font-semibold">Selfstacker couldn&apos;t open just now.</p>
      <p className="mt-1 max-w-sm text-sm text-muted">
        Your data is safe. This usually means a slow or dropped connection. Try again in a moment.
      </p>
      <Button className="mt-5" onClick={() => location.reload()}>
        Try again
      </Button>
    </main>
  );
}
