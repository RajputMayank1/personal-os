"use client";

import { useRouter } from "next/navigation";
import { useState } from "react";
import { useMutation } from "@/components/use-mutation";
import { Button } from "@/components/ui";
import { DeleteButton } from "@/components/form-bits";
import type { Tracker } from "@/lib/calc/trackers";
import { archiveTracker, deleteTracker } from "./actions";
import { TrackerForm } from "./tracker-form";

export function ManageTracker({ tracker }: { tracker: Tracker }) {
  const [editing, setEditing] = useState(false);
  const { run, pending } = useMutation();
  const router = useRouter();
  if (editing) return <TrackerForm tracker={tracker} onDone={() => setEditing(false)} />;
  return (
    <div className="flex flex-wrap items-center gap-2">
      <Button type="button" variant="secondary" onClick={() => setEditing(true)}>
        Edit fields
      </Button>
      <Button type="button" variant="ghost" disabled={pending} onClick={() => run(() => archiveTracker(tracker.id, !tracker.archived), undefined, { success: tracker.archived ? "Restored" : "Archived. Its history is kept." })}>
        {tracker.archived ? "Restore" : "Archive"}
      </Button>
      <DeleteButton
        label={tracker.name}
        disabled={pending}
        onConfirm={() =>
          run(async () => {
            const r = await deleteTracker(tracker.id);
            if (r.ok) router.push("/trackers");
            return r;
          })
        }
      />
    </div>
  );
}

export function RestoreTracker({ id }: { id: string }) {
  const { run, pending } = useMutation();
  return (
    <button type="button" disabled={pending} onClick={() => run(() => archiveTracker(id, false))} className="text-xs font-medium text-accent">
      Restore
    </button>
  );
}
