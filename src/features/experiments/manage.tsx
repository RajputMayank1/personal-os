"use client";

import { useRouter } from "next/navigation";
import { useMutation } from "@/components/use-mutation";
import { Button } from "@/components/ui";
import { DeleteButton } from "@/components/form-bits";
import { deleteExperiment, stopExperiment } from "./actions";

export function ManageExperiment({ id, title, canStop }: { id: string; title: string; canStop: boolean }) {
  const { run, pending } = useMutation();
  const router = useRouter();
  return (
    <div className="flex items-center gap-2">
      {canStop && (
        <Button type="button" variant="secondary" disabled={pending} onClick={() => run(() => stopExperiment(id), undefined, { success: "Ended. Your results so far are kept." })}>
          End early
        </Button>
      )}
      <DeleteButton
        label={title}
        disabled={pending}
        onConfirm={() =>
          run(async () => {
            const r = await deleteExperiment(id);
            if (r.ok) router.push("/experiments");
            return r;
          })
        }
      />
    </div>
  );
}
