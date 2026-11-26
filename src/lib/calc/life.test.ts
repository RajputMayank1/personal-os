import { describe, expect, it } from "vitest";
import { addMonths, contactOverdue, favorBalance, lifeAlerts, lifeMilestones, nextBirthday, nextDue, urgency, whenText, type Favor, type LifeItem, type Person } from "./life";

const today = "2026-11-25";
const item = (o: Partial<LifeItem>): LifeItem => ({ id: "i", kind: "other", title: "Thing", due_date: today, repeat_months: null, remind_days: 30, note: null, archived: false, ...o });
const person = (o: Partial<Person>): Person => ({
  id: "p",
  name: "Asha",
  relation: null,
  birthday_month: null,
  birthday_day: null,
  birth_year: null,
  contact_every_days: null,
  last_contacted: null,
  gift_ideas: null,
  note: null,
  archived: false,
  ...o,
});

describe("life admin", () => {
  it("adds months safely", () => {
    expect(addMonths("2026-01-31", 1)).toBe("2026-02-28");
    expect(addMonths("2026-11-15", 6)).toBe("2027-05-15");
    expect(addMonths("2024-02-29", 12)).toBe("2025-02-28");
  });

  it("rolls repeating items forward past today", () => {
    expect(nextDue({ due_date: "2026-11-20", repeat_months: 6 }, today)).toBe("2027-05-20");
    expect(nextDue({ due_date: "2025-01-10", repeat_months: 6 }, today)).toBe("2027-01-10");
    expect(nextDue({ due_date: "2026-12-01", repeat_months: null }, today)).toBeNull();
  });

  it("knows what's soon and says it plainly", () => {
    expect(urgency({ due_date: "2026-12-10", remind_days: 30 }, today)).toEqual({ days: 15, urgency: "soon" });
    expect(urgency({ due_date: "2027-06-10", remind_days: 30 }, today).urgency).toBe("later");
    expect(whenText(-3, "Expires")).toBe("Expired 3 days ago");
    expect(whenText(-1)).toBe("1 day overdue");
    expect(whenText(0)).toBe("Due today");
    expect(whenText(200, "Expires")).toBe("Expires in 7 months");
  });
});

describe("people", () => {
  it("finds the next birthday and age", () => {
    expect(nextBirthday(person({ birthday_month: 11, birthday_day: 30, birth_year: 1990 }), today)).toEqual({ date: "2026-11-30", days: 5, turns: 36 });
    expect(nextBirthday(person({ birthday_month: 1, birthday_day: 2 }), today)).toEqual({ date: "2027-01-02", days: 38, turns: null });
    expect(nextBirthday(person({ birthday_month: 2, birthday_day: 29 }), today)!.date).toBe("2027-02-28");
    expect(nextBirthday(person({ birthday_month: 11, birthday_day: 25 }), today)!.days).toBe(0);
  });

  it("knows when to get in touch", () => {
    expect(contactOverdue(person({ contact_every_days: 14, last_contacted: "2026-11-20" }), today)).toBeNull();
    expect(contactOverdue(person({ contact_every_days: 14, last_contacted: "2026-11-01" }), today)).toBe(10);
    expect(contactOverdue(person({ contact_every_days: 14 }), today, "2026-11-11")).toBe(0);
  });
});

describe("alerts and morning reminder", () => {
  const items = [item({ id: "a", kind: "document", title: "Passport", due_date: "2026-11-22" }), item({ id: "b", kind: "vehicle", title: "Car service", due_date: "2026-11-26", remind_days: 14 }), item({ id: "c", title: "Far", due_date: "2027-09-01" })];
  const people = [person({ id: "x", name: "Asha", birthday_month: 11, birthday_day: 30, gift_ideas: "Book\nPlant" }), person({ id: "y", name: "Ravi", contact_every_days: 7, last_contacted: "2026-11-11" })];

  it("lists what needs attention, soonest first", () => {
    expect(lifeAlerts(items, people, today).map((a) => a.text)).toEqual([
      "Passport: Expired 3 days ago",
      "Car service: Due tomorrow",
      "Get in touch with Ravi (7 days past)",
      "Asha's birthday in 5 days · 2 gift ideas",
    ]);
  });

  it("only notifies on milestone days", () => {
    expect(lifeMilestones(items, people, today)).toEqual(["Car service due tomorrow", "Time to get in touch with Ravi"]);
    expect(lifeMilestones(items, people, "2026-11-23")).toEqual(["Asha's birthday in a week"]);
    expect(lifeMilestones(items, people, "2026-11-29")).toEqual(["Passport expired 7 days ago", "Asha's birthday tomorrow"]);
  });
});

describe("favorBalance", () => {
  it("counts open favors and money each way", () => {
    const f = (o: Partial<Favor>): Favor => ({ id: "f", person_id: "p", direction: "i_owe", what: "x", amount: null, happened_on: "2026-11-01", settled_on: null, ...o });
    expect(favorBalance([f({ amount: "500" }), f({}), f({ direction: "they_owe", amount: 200 }), f({ amount: 999, settled_on: "2026-11-02" })])).toEqual({ iOwe: 2, theyOwe: 1, iOweMoney: 500, theyOweMoney: 200 });
  });
});
