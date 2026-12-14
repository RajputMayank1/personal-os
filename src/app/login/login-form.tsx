"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { Button, Field, cn, inputClass } from "@/components/ui";
import { PasswordInput } from "@/components/password-input";

type Mode = "link" | "password";
type Status = "idle" | "busy" | "sent" | "confirm" | "reset" | "error";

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

  // Emails a link that signs you in and opens Settings → Password, where you pick a new one.
  // Also how someone who joined with an email link adds a password for the first time.
  async function forgot() {
    if (status === "busy") return;
    if (!email) return fail("Type your email above first.");
    setStatus("busy");
    const { error } = await createClient().auth.resetPasswordForEmail(email, {
      redirectTo: `${redirectTo()}?next=${encodeURIComponent("/settings#password")}`,
    });
    return error ? fail(error.message) : setStatus("reset");
  }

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
      if (error) return fail(error.message === "Invalid login credentials" ? "Wrong email or password. If you joined with an email link and haven't set a password yet, tap \"Forgot password, or never set one?\" below." : error.message);
    }
    router.replace("/");
    router.refresh();
  }

  const [googleBusy, setGoogleBusy] = useState(false);
  // Coming back from Google with the back button: make the button usable again.
  useEffect(() => {
    const reset = () => setGoogleBusy(false);
    window.addEventListener("pageshow", reset);
    return () => window.removeEventListener("pageshow", reset);
  }, []);
  async function google() {
    setGoogleBusy(true);
    const { error } = await createClient().auth.signInWithOAuth({
      provider: "google",
      options: { redirectTo: redirectTo(), queryParams: { prompt: "select_account" } },
    });
    // On success the browser is already on its way to Google.
    if (error) {
      setGoogleBusy(false);
      setError(`Couldn't open Google sign-in: ${error.message}`);
      setStatus("error");
    }
  }

  if (status === "sent" || status === "confirm" || status === "reset") {
    return (
      <div className="mt-6 glass rounded-2xl border p-5 text-sm">
        <p className="font-medium">Check your email</p>
        <p className="mt-1 text-muted">
          {status === "sent"
            ? `We sent a sign-in link to ${email}. Open it on this device.`
            : status === "reset"
              ? `We sent a link to ${email}. Open it, and you'll be signed in and asked to choose a new password.`
              : `We sent a confirmation link to ${email}. Open it, then sign in with your password.`}
        </p>
      </div>
    );
  }

  return (
    <div className="mt-6 space-y-4 glass rounded-2xl border p-5">
      {GOOGLE_ENABLED && (
        <>
          <button
            type="button"
            onClick={google}
            disabled={googleBusy}
            className="flex h-11 w-full items-center justify-center gap-3 rounded-lg border border-border bg-white text-sm font-medium text-[#1f1f1f] shadow-sm transition hover:bg-[#f8f8f8] disabled:opacity-60"
          >
            <GoogleLogo />
            {googleBusy ? "Opening Google…" : "Continue with Google"}
          </button>
          <div className="flex items-center gap-3 text-xs text-muted">
            <span className="h-px flex-1 bg-border" /> or use your email <span className="h-px flex-1 bg-border" />
          </div>
        </>
      )}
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
            <PasswordInput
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
          <div className="space-y-2 text-center text-xs">
            {!creating && (
              <button type="button" onClick={forgot} className="w-full text-accent">
                Forgot password, or never set one?
              </button>
            )}
            <button type="button" onClick={() => setCreating(!creating)} className="w-full text-accent">
              {creating ? "I already have an account" : "New here? Create an account with a password"}
            </button>
          </div>
        )}
      </form>

    </div>
  );
}

/** Google's "G" mark, as Google's sign-in button guidelines ask. */
function GoogleLogo() {
  return (
    <svg viewBox="0 0 48 48" className="size-5" aria-hidden>
      <path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z" />
      <path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z" />
      <path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z" />
      <path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z" />
    </svg>
  );
}
