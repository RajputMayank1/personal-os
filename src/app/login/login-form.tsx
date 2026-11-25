"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { Button, Field, cn, inputClass } from "@/components/ui";

type Mode = "link" | "password";
type Status = "idle" | "busy" | "sent" | "confirm" | "error";

// Only show Google once it's configured in Supabase (Authentication → Providers).
const GOOGLE_ENABLED = process.env.NEXT_PUBLIC_GOOGLE_AUTH === "1";

export function LoginForm() {
  // Signed out: remove any saved copies of the app's pages from this device.
  useEffect(() => {
    if (!("caches" in window)) return;
    caches.keys().then((keys) => keys.filter((k) => k.startsWith("pages-")).forEach((k) => caches.delete(k))).catch(() => {});
  }, []);
  const router = useRouter();
  const [mode, setMode] = useState<Mode>("link");
  const [creating, setCreating] = useState(false);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [status, setStatus] = useState<Status>("idle");
  const [error, setError] = useState("");

  const redirectTo = () => `${window.location.origin}/auth/callback`;
  const fail = (message: string) => {
    setError(message);
    setStatus("error");
  };

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    if (status === "busy") return;
    setStatus("busy");
    const auth = createClient().auth;

    if (mode === "link") {
      const { error } = await auth.signInWithOtp({ email, options: { emailRedirectTo: redirectTo() } });
      return error ? fail(error.message) : setStatus("sent");
    }

    if (creating) {
      const { data, error } = await auth.signUp({ email, password, options: { emailRedirectTo: redirectTo() } });
      if (error) return fail(error.message);
      // With email confirmation on, there's no session until the link is clicked.
      if (!data.session) return setStatus("confirm");
    } else {
      const { error } = await auth.signInWithPassword({ email, password });
      if (error) return fail(error.message === "Invalid login credentials" ? "Wrong email or password." : error.message);
    }
    router.replace("/");
    router.refresh();
  }

  async function google() {
    await createClient().auth.signInWithOAuth({ provider: "google", options: { redirectTo: redirectTo() } });
  }

  if (status === "sent" || status === "confirm") {
    return (
      <div className="mt-6 rounded-xl border border-border bg-surface p-5 text-sm">
        <p className="font-medium">Check your email</p>
        <p className="mt-1 text-muted">
          {status === "sent"
            ? `We sent a sign-in link to ${email}. Open it on this device.`
            : `We sent a confirmation link to ${email}. Open it, then sign in with your password.`}
        </p>
      </div>
    );
  }

  return (
    <div className="mt-6 space-y-4 rounded-xl border border-border bg-surface p-5">
      <div role="tablist" className="grid grid-cols-2 rounded-lg bg-surface-2 p-1 text-sm">
        {(
          [
            ["link", "Email link"],
            ["password", "Password"],
          ] as const
        ).map(([m, label]) => (
          <button
            key={m}
            type="button"
            role="tab"
            aria-selected={mode === m}
            onClick={() => {
              setMode(m);
              setStatus("idle");
            }}
            className={cn("rounded-md py-1.5", mode === m ? "bg-surface font-medium shadow-sm" : "text-muted")}
          >
            {label}
          </button>
        ))}
      </div>

      <form onSubmit={submit} className="space-y-3">
        <Field label="Email">
          <input type="email" name="email" required autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} className={inputClass} />
        </Field>
        {mode === "password" && (
          <Field label="Password" hint={creating ? "At least 8 characters" : undefined}>
            <input
              type="password"
              name="password"
              required
              minLength={creating ? 8 : undefined}
              autoComplete={creating ? "new-password" : "current-password"}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              className={inputClass}
            />
          </Field>
        )}
        <Button type="submit" className="w-full" disabled={status === "busy"}>
          {status === "busy"
            ? "Please wait…"
            : mode === "link"
              ? "Email me a sign-in link"
              : creating
                ? "Create account"
                : "Sign in"}
        </Button>
        {status === "error" && <p role="alert" className="text-sm text-bad">{error}</p>}
        {mode === "password" && (
          <button type="button" onClick={() => setCreating(!creating)} className="w-full text-center text-xs text-accent">
            {creating ? "I already have an account" : "New here? Create an account with a password"}
          </button>
        )}
      </form>

      {GOOGLE_ENABLED && (
        <>
          <div className="flex items-center gap-3 text-xs text-muted">
            <span className="h-px flex-1 bg-border" /> or <span className="h-px flex-1 bg-border" />
          </div>
          <Button variant="secondary" className="w-full" onClick={google}>
            Continue with Google
          </Button>
        </>
      )}
    </div>
  );
}
