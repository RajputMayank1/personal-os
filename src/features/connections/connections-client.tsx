"use client";

import { useEffect, useState } from "react";
import { RefreshCw } from "lucide-react";
import { Button } from "@/components/ui";
import { useMutation, withToast } from "@/components/use-mutation";
import { syncNow } from "@/components/data-sync";
import { disconnectApp, syncAppNow } from "./actions";

export function SyncButton({ provider }: { provider: string }) {
  const { pending, run } = useMutation({ offline: false });
  return (
    <Button type="button" variant="secondary" disabled={pending} onClick={() => run(withToast(() => syncAppNow(provider)))}>
      <RefreshCw className={pending ? "size-4 animate-spin" : "size-4"} />
      {pending ? "Syncing…" : "Sync now"}
    </Button>
  );
}

export function DisconnectButton({ provider, name }: { provider: string; name: string }) {
  const { pending, run } = useMutation({ offline: false });
  const [asking, setAsking] = useState(false);
  if (!asking)
    return (
      <Button type="button" variant="ghost" onClick={() => setAsking(true)}>
        Disconnect
      </Button>
    );
  return (
    <div className="w-full space-y-2 rounded-lg border border-border p-3 text-sm">
      <p>Stop syncing {name}? Steps, sleep, weight and heart readings already brought in stay.</p>
      <div className="flex flex-wrap gap-2">
        <Button type="button" variant="danger" disabled={pending} onClick={() => run(withToast(() => disconnectApp(provider, false)))}>
          Disconnect, keep workouts
        </Button>
        <Button type="button" variant="secondary" disabled={pending} onClick={() => run(withToast(() => disconnectApp(provider, true)))}>
          Disconnect and remove its workouts
        </Button>
        <Button type="button" variant="ghost" onClick={() => setAsking(false)}>
          Cancel
        </Button>
      </div>
    </div>
  );
}

/** Right after connecting, the first sync runs in the background: check back a few times until it's in. */
export function WaitForFirstSync({ waiting }: { waiting: boolean }) {
  useEffect(() => {
    if (!waiting) return;
    let n = 0;
    const t = setInterval(() => {
      if (++n > 10) clearInterval(t);
      void syncNow();
    }, 3000);
    return () => clearInterval(t);
  }, [waiting]);
  return null;
}
