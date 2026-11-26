import Link from "next/link";
import { Logo } from "@/components/logo";

export default function NotFound() {
  return (
    <main className="flex min-h-dvh flex-col items-center justify-center px-4 text-center">
      <Logo className="size-14" />
      <h1 className="mt-5 text-xl font-semibold">Page not found</h1>
      <p className="mt-1 text-sm text-muted">That page doesn&apos;t exist or has moved.</p>
      <Link href="/" className="mt-5 inline-flex h-10 items-center rounded-lg bg-accent px-4 text-sm font-medium text-on-accent">
        Back to Today
      </Link>
    </main>
  );
}
