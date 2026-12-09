"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { Button, cn } from "@/components/ui";
import { toast } from "@/components/toast";
import { PRO_PRICES, TRIAL_DAYS, type ProPlan } from "@/lib/pro-plan";
import { cancelPro, confirmCheckout, startCheckout, startTrial } from "./actions";
import { usePlayApp } from "./play-app";

type RazorpayResponse = { razorpay_payment_id: string; razorpay_subscription_id: string; razorpay_signature: string };
type RazorpayCheckout = { open: () => void; on: (event: string, fn: (r: { error?: { description?: string } }) => void) => void };
declare global {
  interface Window {
    Razorpay?: new (options: Record<string, unknown>) => RazorpayCheckout;
  }
}

function loadCheckout(): Promise<boolean> {
  if (window.Razorpay) return Promise.resolve(true);
  return new Promise((resolve) => {
    const s = document.createElement("script");
    s.src = "https://checkout.razorpay.com/v1/checkout.js";
    s.onload = () => resolve(!!window.Razorpay);
    s.onerror = () => resolve(false);
    document.body.appendChild(s);
  });
}

const money = (n: number) => `₹${n.toLocaleString("en-IN")}`;

/** Plan picker and buy button. Inside the Play app, buying isn't offered (Play policy). */
export function BuyPro({ canTrial, paymentsReady, renewing }: { canTrial: boolean; paymentsReady: boolean; renewing: boolean }) {
  const play = usePlayApp();
  const router = useRouter();
  const [plan, setPlan] = useState<ProPlan>("year");
  const [busy, setBusy] = useState(false);
  const [pending, start] = useTransition();

  if (play === null) return <div className="h-40" />;
  if (play)
    return (
      <p className="rounded-xl bg-surface-2 p-4 text-sm text-muted">
        Pro can&apos;t be bought in this app yet. If you already have Pro on your account, it&apos;s switched on here automatically.
      </p>
    );
  if (renewing) return null;

  async function buy() {
    setBusy(true);
    try {
      const [ready, res] = await Promise.all([loadCheckout(), startCheckout(plan)]);
      if (!res.ok) return void toast(res.error, { tone: "error" });
      if (!ready || !window.Razorpay) return void toast("Couldn't load the payment page. Check your connection.", { tone: "error" });
      const rzp = new window.Razorpay({
        key: res.keyId,
        subscription_id: res.subscriptionId,
        name: "SelfStacker",
        description: plan === "year" ? "Pro, yearly" : "Pro, monthly",
        prefill: res.email ? { email: res.email } : undefined,
        theme: { color: "#3b5bdb" },
        handler: async (r: RazorpayResponse) => {
          const out = await confirmCheckout({ paymentId: r.razorpay_payment_id, subscriptionId: r.razorpay_subscription_id, signature: r.razorpay_signature });
          toast(out.ok ? (out.message ?? "Welcome to Pro") : out.error, { tone: out.ok ? "info" : "error", ms: 5000 });
          router.refresh();
        },
      });
      rzp.on("payment.failed", (r) => toast(r.error?.description ?? "The payment didn't go through.", { tone: "error" }));
      rzp.open();
    } finally {
      setBusy(false);
    }
  }

  const yearlyMonthly = Math.round(PRO_PRICES.year / 12);
  const saving = Math.round((1 - PRO_PRICES.year / (PRO_PRICES.month * 12)) * 100);

  return (
    <div className="space-y-3">
      <div className="grid grid-cols-2 gap-3" role="radiogroup" aria-label="Plan">
        {(["year", "month"] as const).map((p) => (
          <button
            key={p}
            type="button"
            role="radio"
            aria-checked={plan === p}
            onClick={() => setPlan(p)}
            className={cn(
              "rounded-2xl border p-4 text-left transition",
              plan === p ? "border-accent bg-accent-soft/50 ring-2 ring-accent/30" : "border-border bg-surface hover:bg-surface-2",
            )}
          >
            <div className="flex items-center justify-between text-xs font-medium text-muted">
              {p === "year" ? "Yearly" : "Monthly"}
              {p === "year" && saving > 0 && <span className="rounded-full bg-good/15 px-2 py-0.5 text-good">Save {saving}%</span>}
            </div>
            <div className="mt-1 text-xl font-semibold tabular-nums">
              {money(PRO_PRICES[p])}
              <span className="text-sm font-normal text-muted">/{p === "year" ? "year" : "month"}</span>
            </div>
            {p === "year" && <div className="text-xs text-muted">{money(yearlyMonthly)} a month</div>}
          </button>
        ))}
      </div>
      <div className="flex flex-wrap items-center gap-2">
        <Button onClick={buy} disabled={!paymentsReady || busy}>
          {busy ? "Opening…" : `Get Pro for ${money(PRO_PRICES[plan])}`}
        </Button>
        {canTrial && (
          <Button
            variant="secondary"
            disabled={pending}
            onClick={() =>
              start(async () => {
                const r = await startTrial();
                toast(r.ok ? (r.message ?? "Trial started") : r.error, { tone: r.ok ? "info" : "error" });
                router.refresh();
              })
            }
          >
            Try free for {TRIAL_DAYS} days
          </Button>
        )}
      </div>
      <p className="text-xs text-muted">
        {paymentsReady
          ? "Pay with UPI, card or net banking through Razorpay. Renews automatically; cancel any time here and keep Pro until the end of what you've paid for."
          : "Payments aren't switched on yet."}
      </p>
    </div>
  );
}

export function CancelPro() {
  const [pending, start] = useTransition();
  const [sure, setSure] = useState(false);
  const router = useRouter();
  if (!sure)
    return (
      <Button variant="ghost" className="text-muted" onClick={() => setSure(true)}>
        Cancel subscription
      </Button>
    );
  return (
    <div className="flex flex-wrap items-center gap-2 text-sm">
      <span>Stop renewing? You keep Pro until the end of what you&apos;ve paid for.</span>
      <Button
        variant="danger"
        disabled={pending}
        onClick={() =>
          start(async () => {
            const r = await cancelPro();
            toast(r.ok ? (r.message ?? "Cancelled") : r.error, { tone: r.ok ? "info" : "error", ms: 5000 });
            setSure(false);
            router.refresh();
          })
        }
      >
        {pending ? "Cancelling…" : "Yes, cancel"}
      </Button>
      <Button variant="ghost" onClick={() => setSure(false)}>
        Keep it
      </Button>
    </div>
  );
}
