"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { Lock } from "lucide-react";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { toast } from "@/components/toast";
import { useMutation, withToast } from "@/components/use-mutation";
import type { ActionResult } from "@/lib/types";
import { lockNow, removePin, saveLockMinutes, savePin } from "./actions";
import { tellServiceWorker } from "./pin-lock";

const CHOICES: { value: number; label: string }[] = [
  { value: 0, label: "Straight away" },
  { value: 1, label: "After 1 minute away" },
  { value: 5, label: "After 5 minutes away" },
  { value: 15, label: "After 15 minutes away" },
  { value: 60, label: "After 1 hour away" },
];

const digits = (s: string) => s.replace(/\D/g, "").slice(0, 8);
const pinInput = cn(inputClass, "tracking-[0.4em]");

/** Settings: turn the PIN on, change when it locks, change it, or turn it off. */
export function PinSettings({ enabled, lockMinutes, pro, available }: { enabled: boolean; lockMinutes: number; pro: boolean; available: boolean }) {
  const router = useRouter();
  const { run } = useMutation({ offline: false });
  const [mode, setMode] = useState<null | "change" | "off">(null);
  const [current, setCurrent] = useState("");
  const [next, setNext] = useState("");
  const [confirm, setConfirm] = useState("");
  const [minutes, setMinutes] = useState(lockMinutes);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => tellServiceWorker(enabled ? "private" : "public"), [enabled]);

  const reset = () => {
    setMode(null);
    setCurrent("");
    setNext("");
    setConfirm("");
    setError(null);
  };
  const go = async (fn: () => Promise<ActionResult>) => {
    setBusy(true);
    setError(null);
    try {
      const r = await fn();
      if (r.ok) {
        if (r.message) toast(r.message);
        reset();
        router.refresh();
      } else setError(r.error);
    } catch {
      setError("Couldn't save. Please try again.");
    }
    setBusy(false);
  };

  if (!available) return <p className="text-sm text-muted">The privacy lock needs the server&apos;s secret key set up (see docs/PRO.md).</p>;

  if (!enabled) {
    if (!pro)
      return (
        <p className="text-sm text-muted">
          Ask for a PIN whenever the app opens, so nobody browses your journal or money on your phone.{" "}
          <a href="/pro" className="text-accent">
            Part of Pro
          </a>
        </p>
      );
    return (
      <form
        className="space-y-3"
        onSubmit={(e) => {
          e.preventDefault();
          if (next.length < 4) return setError("Choose 4 to 8 digits");
          if (next !== confirm) return setError("The two PINs don't match");
          go(() => savePin(next, null, minutes));
        }}
      >
        <p className="text-sm text-muted">Ask for a PIN whenever the app opens. Nothing from your account is shown until it&apos;s right.</p>
        <div className="grid gap-3 sm:grid-cols-3">
          <Field label="New PIN (4 to 8 digits)">
            <input value={next} onChange={(e) => setNext(digits(e.target.value))} type="password" inputMode="numeric" autoComplete="new-password" className={pinInput} />
          </Field>
          <Field label="Type it again">
            <input value={confirm} onChange={(e) => setConfirm(digits(e.target.value))} type="password" inputMode="numeric" autoComplete="new-password" className={pinInput} />
          </Field>
          <Field label="Lock">
            <select value={minutes} onChange={(e) => setMinutes(Number(e.target.value))} className={inputClass}>
              {CHOICES.map((c) => (
                <option key={c.value} value={c.value}>
                  {c.label}
                </option>
              ))}
            </select>
          </Field>
        </div>
        <div className="flex items-center gap-3">
          <Button type="submit" disabled={busy}>
            <Lock className="size-4" /> Turn on
          </Button>
          {error && <p className="text-xs text-bad">{error}</p>}
        </div>
        <p className="text-xs text-muted">Forget it and you can turn it off by signing in again.</p>
      </form>
    );
  }

  return (
    <div className="space-y-3 text-sm">
      <p className="text-muted">The app asks for your PIN when it opens.</p>
      <div className="flex flex-wrap items-end gap-2">
        <Field label="Lock">
          <select
            value={minutes}
            onChange={(e) => {
              const v = Number(e.target.value);
              const was = minutes;
              setMinutes(v);
              run(withToast(() => saveLockMinutes(v)), undefined, { undo: () => setMinutes(was) });
            }}
            className={inputClass}
          >
            {CHOICES.map((c) => (
              <option key={c.value} value={c.value}>
                {c.label}
              </option>
            ))}
          </select>
        </Field>
        <Button type="button" variant="secondary" onClick={() => lockNow().then(() => router.refresh())}>
          <Lock className="size-4" /> Lock now
        </Button>
        <Button type="button" variant="ghost" onClick={() => setMode(mode === "change" ? null : "change")}>
          Change PIN
        </Button>
        <Button type="button" variant="ghost" onClick={() => setMode(mode === "off" ? null : "off")}>
          Turn off
        </Button>
      </div>
      {mode && (
        <form
          className="space-y-3 rounded-lg border border-border p-3"
          onSubmit={(e) => {
            e.preventDefault();
            if (current.length < 4) return setError("Enter your current PIN");
            if (mode === "off") return go(() => removePin(current));
            if (next.length < 4) return setError("Choose 4 to 8 digits");
            if (next !== confirm) return setError("The two new PINs don't match");
            go(() => savePin(next, current, minutes));
          }}
        >
          <div className="grid gap-3 sm:grid-cols-3">
            <Field label="Current PIN">
              <input value={current} onChange={(e) => setCurrent(digits(e.target.value))} type="password" inputMode="numeric" autoComplete="current-password" className={pinInput} />
            </Field>
            {mode === "change" && (
              <>
                <Field label="New PIN">
                  <input value={next} onChange={(e) => setNext(digits(e.target.value))} type="password" inputMode="numeric" autoComplete="new-password" className={pinInput} />
                </Field>
                <Field label="Type it again">
                  <input value={confirm} onChange={(e) => setConfirm(digits(e.target.value))} type="password" inputMode="numeric" autoComplete="new-password" className={pinInput} />
                </Field>
              </>
            )}
          </div>
          <div className="flex items-center gap-3">
            <Button type="submit" variant={mode === "off" ? "danger" : "primary"} disabled={busy}>
              {mode === "off" ? "Turn off the PIN" : "Change PIN"}
            </Button>
            <Button type="button" variant="ghost" onClick={reset}>
              Cancel
            </Button>
            {error && <p className="text-xs text-bad">{error}</p>}
          </div>
        </form>
      )}
    </div>
  );
}
