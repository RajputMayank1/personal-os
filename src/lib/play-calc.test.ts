import { describe, expect, it } from "vitest";
import { playPlan, playUpdate } from "./play-calc";

const now = new Date("2027-01-10T00:00:00Z");
const sub = (state: string, expiry = "2027-02-10T00:00:00Z", basePlanId = "monthly") => ({
  subscriptionState: state,
  lineItems: [{ productId: "pro", expiryTime: expiry, offerDetails: { basePlanId }, autoRenewingPlan: { autoRenewEnabled: state === "SUBSCRIPTION_STATE_ACTIVE" } }],
});

describe("playUpdate", () => {
  it("an active subscription is Pro until it expires", () => {
    const u = playUpdate(sub("SUBSCRIPTION_STATE_ACTIVE"), "tok", now);
    expect(u).toMatchObject({ provider: "play", plan: "month", status: "active", provider_subscription_id: "tok", pro_until: "2027-02-10T00:00:00.000Z", cancel_at_period_end: false });
  });

  it("a cancelled one keeps Pro to the end of the paid period", () => {
    const u = playUpdate(sub("SUBSCRIPTION_STATE_CANCELED", "2027-01-20T00:00:00Z", "yearly"), "tok", now);
    expect(u.pro_until).toBe("2027-01-20T00:00:00.000Z");
    expect(u.cancel_at_period_end).toBe(true);
    expect(u.plan).toBe("year");
  });

  it("on hold or expired ends Pro now", () => {
    expect(playUpdate(sub("SUBSCRIPTION_STATE_ON_HOLD"), "t", now).pro_until).toBe(now.toISOString());
    expect(playUpdate(sub("SUBSCRIPTION_STATE_EXPIRED", "2027-01-01T00:00:00Z"), "t", now).pro_until).toBe(now.toISOString());
  });

  it("reads the plan from the base plan id", () => {
    expect(playPlan("pro-monthly")).toBe("month");
    expect(playPlan("annual")).toBe("year");
    expect(playPlan("weird")).toBeNull();
  });
});
