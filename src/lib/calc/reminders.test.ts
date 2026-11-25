import { describe, expect, it } from "vitest";
import { dailyReminders, inWindow, listNames, localClock } from "./reminders";

describe("reminders", () => {
  it("reads the clock in the user's time zone", () => {
    expect(localClock(new Date("2026-11-25T15:00:00Z"), "Asia/Kolkata")).toEqual({ date: "2026-11-25", minutes: 20 * 60 + 30 });
    expect(localClock(new Date("2026-11-25T20:00:00Z"), "Asia/Kolkata")).toEqual({ date: "2026-11-26", minutes: 90 });
  });

  it("sends from the set time for 3 hours", () => {
    expect(inWindow("21:00", 20 * 60 + 59)).toBe(false);
    expect(inWindow("21:00:00", 21 * 60)).toBe(true);
    expect(inWindow("21:00", 23 * 60 + 59)).toBe(true);
    expect(inWindow("21:00", 24 * 60)).toBe(false);
    expect(inWindow(null, 600)).toBe(false);
  });

  const base = { minutes: 21 * 60 + 10, checkinTime: "21:00", habitTime: "20:00", checkedIn: false, habitsLeft: ["Read", "Walk"], sent: new Set<string>() };

  it("reminds about the check-in and habits that are left", () => {
    const r = dailyReminders(base);
    expect(r.map((x) => x.kind)).toEqual(["checkin", "habits"]);
    expect(r[1].title).toBe("2 habits left today");
    expect(r[1].body).toBe("Still to do: Read, Walk.");
  });

  it("stays quiet when done, already sent, or turned off", () => {
    expect(dailyReminders({ ...base, checkedIn: true, habitsLeft: [] })).toEqual([]);
    expect(dailyReminders({ ...base, sent: new Set(["checkin:", "habits:"]) })).toEqual([]);
    expect(dailyReminders({ ...base, checkinTime: null, habitTime: null })).toEqual([]);
  });

  it("shortens long lists", () => {
    expect(listNames(["a", "b", "c", "d", "e"])).toBe("a, b, c and 2 more");
  });
});
