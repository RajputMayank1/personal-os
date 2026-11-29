import { redirect } from "next/navigation";
import { requireUser } from "@/lib/supabase/server";
import { getPinStatus, isUnlocked } from "@/lib/pin-lock";
import { PinLockScreen } from "@/features/pin/pin-lock";
import { Toaster } from "@/components/toast";

export const metadata = { title: "Locked · Personal OS" };

/** Only paths inside the app, never another site. */
const safeNext = (n: string | undefined) => (n && n.startsWith("/") && !n.startsWith("//") && !n.startsWith("/\\") ? n : "/");

export default async function UnlockPage({ searchParams }: { searchParams: Promise<{ next?: string }> }) {
  const { supabase, user } = await requireUser();
  const next = safeNext((await searchParams).next);
  const pin = await getPinStatus(supabase);
  // No PIN on this account: drop this device's reminder of one, then go on.
  if (!pin.enabled) redirect(`/api/pin/forget?next=${encodeURIComponent(next)}`);
  if (await isUnlocked(user, pin)) redirect(next);
  return (
    <div className="min-h-dvh">
      <PinLockScreen length={pin.length} email={user.email ?? ""} justSignedIn={!!user.signedInAt && user.signedInAt > Date.now() / 1000 - 600} next={next} />
      <Toaster />
    </div>
  );
}
