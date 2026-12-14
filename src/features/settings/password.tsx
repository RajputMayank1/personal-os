"use client";

import { useEffect, useRef, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { Button, Field, inputClass } from "@/components/ui";
import { PasswordInput } from "@/components/password-input";

/** Set or change the password for this account, so you can sign in with email + password
 *  as well as an email link or Google. Works the same for accounts that never had one. */
export function PasswordForm() {
  const [password, setPassword] = useState("");
  const [confirm, setConfirm] = useState("");
  const [status, setStatus] = useState<"idle" | "busy" | "done" | "error">("idle");
  const [message, setMessage] = useState("");
  const first = useRef<HTMLInputElement>(null);

  // Arriving from a "forgot password" email: jump straight here.
  useEffect(() => {
    if (window.location.hash === "#password") {
      document.getElementById("password")?.scrollIntoView({ block: "center" });
      first.current?.focus();
    }
  }, []);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    if (status === "busy") return;
    if (password.length < 8) return fail("Use at least 8 characters.");
    if (password !== confirm) return fail("The two passwords don't match.");
    setStatus("busy");
    const { error } = await createClient().auth.updateUser({ password });
    if (error) {
      const reauth = /reauthenticat|recent/i.test(error.message);
      return fail(reauth ? "For safety, sign out and back in (or use “Forgot password” on the sign-in page), then try again." : error.message);
    }
    setPassword("");
    setConfirm("");
    setMessage("Password saved. You can now sign in with your email and this password.");
    setStatus("done");
    if (window.location.hash === "#password") history.replaceState(null, "", window.location.pathname);
  }

  function fail(m: string) {
    setMessage(m);
    setStatus("error");
  }

  return (
    <form onSubmit={submit} className="space-y-3">
      <p className="text-sm text-muted">Set a password to sign in with your email and password. Your email link and Google sign-in keep working too.</p>
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="New password" hint="At least 8 characters">
          <PasswordInput ref={first} autoComplete="new-password" minLength={8} required value={password} onChange={(e) => setPassword(e.target.value)} className={inputClass} />
        </Field>
        <Field label="Type it again">
          <PasswordInput autoComplete="new-password" minLength={8} required value={confirm} onChange={(e) => setConfirm(e.target.value)} className={inputClass} />
        </Field>
      </div>
      <div className="flex items-center gap-3">
        <Button type="submit" disabled={status === "busy"}>{status === "busy" ? "Saving…" : "Save password"}</Button>
        {message && (
          <p role={status === "error" ? "alert" : "status"} className={status === "error" ? "text-sm text-bad" : "text-sm text-good"}>
            {message}
          </p>
        )}
      </div>
    </form>
  );
}
