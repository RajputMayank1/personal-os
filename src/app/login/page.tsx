import { LoginForm } from "./login-form";
import { PlayAppFlag } from "@/features/pro/play-app";

export const metadata = { title: "Sign in · Personal OS" };

export default async function LoginPage({ searchParams }: { searchParams: Promise<{ error?: string; reason?: string; deleted?: string }> }) {
  const { error, reason, deleted } = await searchParams;
  return (
    <main className="flex min-h-dvh items-center justify-center px-4">
      {/* The first screen of a new install: note that we're in the Play app before signing in. */}
      <PlayAppFlag />
      <div className="w-full max-w-sm">
        <h1 className="text-2xl font-semibold tracking-tight">Personal OS</h1>
        <p className="mt-1 text-sm text-muted">A minute a day to see where your time, money and mood go.</p>
        {deleted && <p className="mt-4 rounded-lg bg-surface-2 p-3 text-sm">Your account and data were deleted.</p>}
        {error && (
          <p className="mt-4 rounded-lg bg-bad/10 p-3 text-sm text-bad">
            {error === "google" ? "Google sign-in was cancelled or didn't finish. Please try again." : "That link didn't work or has expired. Please request a new one."}
            {reason && <span className="mt-1 block text-xs opacity-80">Details: {reason}</span>}
          </p>
        )}
        <LoginForm />
        <p className="mt-6 text-center text-xs text-muted">
          <a href="/privacy" className="hover:underline">Privacy policy</a>
        </p>
      </div>
    </main>
  );
}
