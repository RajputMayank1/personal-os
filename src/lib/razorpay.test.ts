import { createHmac } from "node:crypto";
import { beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const { subscriptionUpdate, verifyCheckout, verifyWebhook } = await import("./razorpay");

beforeEach(() => {
  process.env.RAZORPAY_KEY_ID = "rzp_test_x";
  process.env.RAZORPAY_KEY_SECRET = "secret";
  process.env.RAZORPAY_PLAN_MONTH = "plan_m";
  process.env.RAZORPAY_PLAN_YEAR = "plan_y";
  process.env.RAZORPAY_WEBHOOK_SECRET = "whsec";
});

const sub = (status: string, current_end: number | null, plan_id = "plan_m") => ({ id: "sub_1", plan_id, status, current_end });
const DAY = 864e5;

describe("subscriptionUpdate", () => {
  it("runs Pro to the end of the paid period plus 2 days", () => {
    const end = Math.floor(Date.now() / 1000) + 30 * 86400;
    const u = subscriptionUpdate(sub("active", end), null);
    expect(new Date(u.pro_until!).getTime()).toBe(end * 1000 + 2 * DAY);
    expect(u.plan).toBe("month");
    expect(u.cancel_at_period_end).toBeUndefined();
  });

  it("never shortens Pro already granted", () => {
    const later = new Date(Date.now() + 60 * DAY).toISOString();
    const u = subscriptionUpdate(sub("active", Math.floor(Date.now() / 1000) + 86400, "plan_y"), later);
    expect(u.pro_until).toBe(later);
    expect(u.plan).toBe("year");
  });

  it("keeps paid time when cancelled or halted", () => {
    const until = new Date(Date.now() + 5 * DAY).toISOString();
    for (const s of ["cancelled", "halted", "completed"]) {
      const u = subscriptionUpdate(sub(s, Math.floor(Date.now() / 1000) + 100 * 86400), until);
      expect(u.pro_until).toBe(until);
      expect(u.cancel_at_period_end).toBe(true);
    }
  });

  it("gives 2 days while the first charge settles, but nothing for a bare 'created'", () => {
    const a = subscriptionUpdate(sub("authenticated", null), null);
    expect(new Date(a.pro_until!).getTime()).toBeGreaterThan(Date.now() + DAY);
    expect(subscriptionUpdate(sub("created", null), null).pro_until).toBeNull();
    expect(subscriptionUpdate(sub("pending", null), null).pro_until).toBeNull();
  });
});

describe("signatures", () => {
  it("verifies checkout and webhook signatures", () => {
    const sig = createHmac("sha256", "secret").update("pay_1|sub_1").digest("hex");
    expect(verifyCheckout("pay_1", "sub_1", sig)).toBe(true);
    expect(verifyCheckout("pay_2", "sub_1", sig)).toBe(false);
    const body = '{"event":"subscription.charged"}';
    expect(verifyWebhook(body, createHmac("sha256", "whsec").update(body).digest("hex"))).toBe(true);
    expect(verifyWebhook(body, "nope")).toBe(false);
    expect(verifyWebhook(body, null)).toBe(false);
  });
});
