import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { SupabaseClient } from "@supabase/supabase-js";
import { addDays, localToday } from "@/lib/calc/dates";

vi.mock("server-only", () => ({}));
vi.mock("@/lib/pro", () => ({ getEntitlement: async () => ({ pro: true }) }));

import { syncConnection, type ConnectionRow } from "./sync";

type Row = Record<string, unknown>;
const today = localToday("Asia/Kolkata");
const date = (d: string) => {
  const [year, month, day] = d.split("-").map(Number);
  return { year, month, day };
};

/** Just enough of Supabase for a sync: records writes, and can lack synced_vitals. */
function fakeAdmin(opts: { vitals?: Row[]; noVitalsTable?: boolean } = {}) {
  const writes: { table: string; rows: Row | Row[] }[] = [];
  const from = (table: string) => {
    const result =
      table === "synced_vitals"
        ? opts.noVitalsTable
          ? { data: null, error: { code: "PGRST205", message: "Could not find the table" } }
          : { data: opts.vitals ?? [], error: null }
        : { data: [], error: null };
    const q: Row = {};
    for (const m of ["select", "eq", "in", "limit"]) q[m] = () => q;
    q.maybeSingle = async () => ({ data: null, error: null });
    q.then = (ok: (v: unknown) => unknown) => Promise.resolve(result).then(ok);
    for (const m of ["upsert", "update"])
      q[m] = (rows: Row | Row[]) => {
        writes.push({ table, rows });
        return q;
      };
    return q;
  };
  const admin = { from, auth: { admin: { getUserById: async () => ({ data: { user: null } }) } } } as unknown as SupabaseClient;
  return { admin, to: (table: string) => writes.filter((w) => w.table === table).map((w) => w.rows) };
}

const conn: ConnectionRow = {
  user_id: "u1",
  provider: "fitbit",
  external_id: "1",
  access_token: "t",
  refresh_token: null,
  expires_at: null,
  connected_at: `${addDays(today, -90)}T00:00:00Z`,
  last_sync_at: `${today}T00:00:00Z`,
};

let urls: string[];
let answers: Record<string, () => Response>;

beforeEach(() => {
  process.env.GOOGLE_HEALTH_CLIENT_ID = "id";
  process.env.GOOGLE_HEALTH_CLIENT_SECRET = "secret";
  urls = [];
  answers = {
    "daily-heart-rate-variability": () => Response.json({ dataPoints: [{ dailyHeartRateVariability: { date: date(today), averageHeartRateVariabilityMilliseconds: 51.26 } }] }),
    "daily-resting-heart-rate": () =>
      Response.json({ dataPoints: [today, addDays(today, -1)].map((d) => ({ dailyRestingHeartRate: { date: date(d), beatsPerMinute: "57" } })) }),
  };
  vi.stubGlobal("fetch", async (url: string) => {
    urls.push(decodeURIComponent(url).replace(/\+/g, " "));
    const type = /dataTypes\/([^/]+)/.exec(url)?.[1] ?? "";
    return answers[type]?.() ?? Response.json({});
  });
});
afterEach(() => vi.unstubAllGlobals());

const asked = (type: string) => urls.find((u) => u.includes(`/${type}/`));

describe("heart readings from Fitbit", () => {
  it("reads the last 30 days when there are none yet, even on an old connection", async () => {
    const { admin, to } = fakeAdmin();
    expect(await syncConnection(admin, conn)).toMatchObject({ ok: true });
    expect(asked("daily-heart-rate-variability")).toContain(`dataPoints:reconcile?filter=daily_heart_rate_variability.date >= "${addDays(today, -29)}"`);
    expect(asked("daily-resting-heart-rate")).toContain(`daily_resting_heart_rate.date >= "${addDays(today, -29)}"`);
    expect(asked("weight")).toContain(addDays(today, -3));
    // Each reading is written on its own, so a day without one keeps the other.
    expect(to("synced_vitals")).toEqual([
      [{ user_id: "u1", provider: "fitbit", reading_on: today, hrv_ms: 51.3 }],
      [today, addDays(today, -1)].map((d) => ({ user_id: "u1", provider: "fitbit", reading_on: d, resting_bpm: 57 })),
    ]);
  });

  it("looks back only a few days after that", async () => {
    const { admin } = fakeAdmin({ vitals: [{ reading_on: today }] });
    await syncConnection(admin, conn);
    expect(asked("daily-heart-rate-variability")).toContain(addDays(today, -3));
  });

  it("leaves them out, and still syncs, before the migration is run", async () => {
    const { admin, to } = fakeAdmin({ noVitalsTable: true });
    expect(await syncConnection(admin, conn)).toEqual({ ok: true, workouts: 0, days: 0, warning: undefined });
    expect(asked("daily-heart-rate-variability")).toBeUndefined();
    expect(to("synced_vitals")).toEqual([]);
    expect(to("app_connections")).toEqual([expect.objectContaining({ last_error: null })]);
  });

  it("writes nothing for a Fitbit that doesn't measure them", async () => {
    answers = {};
    const { admin, to } = fakeAdmin();
    expect(await syncConnection(admin, conn)).toMatchObject({ ok: true, warning: undefined });
    expect(to("synced_vitals")).toEqual([]);
  });

  it("keeps the rest when one reading fails, and says so", async () => {
    answers["daily-heart-rate-variability"] = () => Response.json({}, { status: 500 });
    const { admin, to } = fakeAdmin();
    const r = await syncConnection(admin, conn);
    expect(r).toMatchObject({ ok: true, warning: expect.stringContaining("500") });
    expect(to("synced_vitals")).toHaveLength(1);
  });
});
