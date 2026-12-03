"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { Button, cn, inputClass } from "@/components/ui";
import { useMutation, withToast } from "@/components/use-mutation";
import { describeDays } from "@/lib/calc/habits";
import { colorOf, TIMES } from "@/lib/habits/templates";
import { decodeSetup } from "@/lib/habits/share-code";
import { importSetup } from "../sheet-actions";

/** Reads a shared template from the link (or a pasted code), shows it, and adds the habits you keep ticked. */
export function ImportSetup({ today, have, initialCode }: { today: string; have: string[]; initialCode: string }) {
  const router = useRouter();
  const { run, pending } = useMutation();
  const [code, setCode] = useState(initialCode);
  const [pasted, setPasted] = useState("");
  const [skip, setSkip] = useState<Set<number>>(new Set());

  // The template travels after the # so it never reaches a server log.
  useEffect(() => {
    const hash = window.location.hash.slice(1);
    if (hash) setCode(hash);
  }, []);

  const setup = code ? decodeSetup(code) : null;
  const owned = (n: string) => have.includes(n.toLowerCase());
  const adding = setup ? setup.h.filter((h, i) => !skip.has(i) && !owned(h.n)).length : 0;

  if (!setup) {
    return (
      <form
        className="glass space-y-3 rounded-2xl border p-4"
        onSubmit={(e) => {
          e.preventDefault();
          setCode(pasted.trim());
        }}
      >
        {code && <p className="rounded-lg bg-bad/10 px-3 py-2 text-sm text-bad">That link or code doesn&apos;t look right. It may have been cut short when it was copied.</p>}
        <label className="block space-y-1">
          <span className="text-xs font-medium text-muted">Paste a template link or code</span>
          <textarea className={cn(inputClass, "h-28 font-mono text-xs")} value={pasted} onChange={(e) => setPasted(e.target.value)} placeholder="https://…/habits/import#… or the code" />
        </label>
        <Button type="submit" disabled={!pasted.trim()}>
          Show the habits
        </Button>
      </form>
    );
  }

  return (
    <div className="glass space-y-4 rounded-2xl border p-4">
      <div>
        <h2 className="text-lg font-semibold">{setup.title}</h2>
        <p className="text-sm text-muted">
          {setup.h.length} {setup.h.length === 1 ? "habit" : "habits"}
          {setup.by ? ` from ${setup.by}` : ""}
          {setup.cols?.length ? ` · columns: ${setup.cols.map((c) => c.n).join(", ")}` : ""}
        </p>
      </div>
      <ul className="space-y-1.5">
        {setup.h.map((h, i) => {
          const mine = owned(h.n);
          const on = !mine && !skip.has(i);
          const c = colorOf(h.c);
          return (
            <li key={i}>
              <label className={cn("flex items-center gap-2.5 rounded-lg border px-2.5 py-2 text-sm", on ? cn(c.border, c.soft) : "border-border", mine ? "opacity-60" : "cursor-pointer")}>
                <input
                  type="checkbox"
                  disabled={mine}
                  checked={on}
                  onChange={() => {
                    const next = new Set(skip);
                    if (next.has(i)) next.delete(i);
                    else next.add(i);
                    setSkip(next);
                  }}
                  className="size-4"
                  aria-label={`Add ${h.n}`}
                />
                <span aria-hidden className="text-lg">{h.e || "✨"}</span>
                <span className="min-w-0 flex-1">
                  <span className="block truncate font-medium">{h.n}</span>
                  <span className="block text-[11px] text-muted">
                    {h.k === "quit" ? "Quit · " : ""}
                    {describeDays(h.d)}
                    {h.t && h.t !== "any" ? ` · ${TIMES.find((t) => t.id === h.t)?.label}` : ""}
                    {h.g ? ` · ${h.g[0]} ${h.g[1]}` : ""}
                  </span>
                </span>
                {mine && <span className="text-[11px] text-muted">You have it</span>}
              </label>
            </li>
          );
        })}
      </ul>
      <div className="flex flex-wrap items-center gap-2">
        <Button
          type="button"
          disabled={pending || adding === 0}
          onClick={() =>
            run(
              withToast(async () => {
                const r = await importSetup(code, today, [...skip]);
                if (r.ok) router.push("/habits/sheet");
                return r;
              }),
            )
          }
        >
          Add {adding} {adding === 1 ? "habit" : "habits"}
        </Button>
        <Button type="button" variant="ghost" onClick={() => { setCode(""); history.replaceState(null, "", location.pathname); }}>
          Use another code
        </Button>
      </div>
      <p className="text-xs text-muted">They start today. You can change days, goals and colours after adding.</p>
    </div>
  );
}
