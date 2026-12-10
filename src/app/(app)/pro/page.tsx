import { Check, Sparkles } from "lucide-react";
import { requireUser } from "@/lib/supabase/server";
import { getEntitlement } from "@/lib/pro";
import { razorpayConfig } from "@/lib/razorpay";
import { PRO_FEATURES } from "@/lib/pro-plan";
import { Card, CardTitle, PageHeader } from "@/components/ui";
import { BuyPro, CancelPro } from "@/features/pro/pro-client";

export const metadata = { title: "Pro · SelfStacker" };

const fmtDate = (iso: string) => new Date(iso).toLocaleDateString("en-IN", { day: "numeric", month: "long", year: "numeric" });

export default async function ProPage() {
  const { supabase, user } = await requireUser();
  const { pro, source, sub } = await getEntitlement(supabase, user);
  const renewing = source === "paid" && sub?.provider === "razorpay" && !sub.cancel_at_period_end && ["active", "authenticated", "pending"].includes(sub.status);
  // Bought in the Android app: Google Play bills and cancels it, not this page.
  const viaPlay = source === "paid" && sub?.provider === "play";

  const status =
    viaPlay
      ? `You have Pro through Google Play. ${sub!.cancel_at_period_end ? `It ends on ${fmtDate(sub!.pro_until!)}.` : `It renews around ${fmtDate(sub!.pro_until!)}.`}`
      : source === "paid"
      ? renewing
        ? `You have Pro${sub?.plan ? ` (${sub.plan === "year" ? "yearly" : "monthly"})` : ""}. It renews around ${fmtDate(sub!.pro_until!)}.`
        : `You have Pro until ${fmtDate(sub!.pro_until!)}. It won't renew.`
      : source === "trial"
        ? `Your free trial runs until ${fmtDate(sub!.pro_until!)}.`
        : source === "listed"
          ? "Pro is switched on for your account."
          : source === "open"
            ? "Every feature is open to everyone right now."
            : "You're on the free plan. Everything you log stays yours either way.";

  return (
    <div className="space-y-5">
      <PageHeader title="SelfStacker Pro" sub={status} />

      <Card>
        <CardTitle>
          <span className="inline-flex items-center gap-1.5">
            <Sparkles className="size-4 text-accent" /> What Pro adds
          </span>
        </CardTitle>
        <ul className="grid gap-3 sm:grid-cols-2">
          {PRO_FEATURES.map((f) => (
            <li key={f.title} className="flex gap-2.5">
              <Check className="mt-0.5 size-4 shrink-0 text-good" />
              <span>
                <span className="block text-sm font-medium">{f.title}</span>
                <span className="block text-xs text-muted">{f.body}</span>
              </span>
            </li>
          ))}
        </ul>
        <p className="mt-4 text-xs text-muted">
          Free keeps the daily check-in, money, health, habits, food, focus, goals, learning, life, travel, journal, history and export.
        </p>
      </Card>

      {viaPlay && (
        <Card>
          <CardTitle>Your subscription</CardTitle>
          <p className="text-sm text-muted">
            To change or cancel it, open the Play Store on your phone → your profile → Payments and subscriptions → Subscriptions.
          </p>
        </Card>
      )}

      {!viaPlay && (source === "free" || source === "trial" || source === "paid") && (
        <Card>
          <CardTitle>{renewing ? "Your subscription" : source === "free" ? "Get Pro" : "Keep Pro"}</CardTitle>
          <BuyPro canTrial={!pro && !sub?.trial_used} paymentsReady={!!razorpayConfig()} renewing={renewing} />
          {renewing && <CancelPro />}
        </Card>
      )}
    </div>
  );
}
