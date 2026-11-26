import { describe, expect, it } from "vitest";
import { collections, costPerUse, tripPhase, tripSpend, type Possession, type Trip } from "./travel";

const trip: Trip = { id: "t", name: "Goa", destination: null, start_date: "2026-12-10", end_date: "2026-12-14", budget: "25000", notes: null };
const thing = (o: Partial<Possession>): Possession => ({ id: "p", name: "x", collection: null, purchase_price: null, purchased_on: null, current_value: null, condition: null, uses: 0, notes: null, gone: false, ...o });

describe("trips", () => {
  it("knows upcoming, current and past", () => {
    expect(tripPhase(trip, "2026-11-26")).toEqual({ phase: "upcoming", days: 14, length: 5 });
    expect(tripPhase(trip, "2026-12-11")).toEqual({ phase: "now", days: 2, length: 5 });
    expect(tripPhase(trip, "2026-12-20").phase).toBe("past");
  });
  it("compares spending with the budget", () => {
    expect(tripSpend(trip, 30000)).toEqual({ spent: 30000, budget: 25000, left: -5000, perDay: 6000, over: true });
    expect(tripSpend({ ...trip, budget: null }, 100).left).toBeNull();
  });
});

describe("stuff", () => {
  it("works out cost per use", () => {
    expect(costPerUse({ purchase_price: "3000", uses: 60 })).toBe(50);
    expect(costPerUse({ purchase_price: 3000, uses: 0 })).toBeNull();
    expect(costPerUse({ purchase_price: null, uses: 4 })).toBeNull();
  });
  it("groups collections with totals, Other last", () => {
    const g = collections([thing({ collection: "Sneakers", purchase_price: 5000, current_value: 3000 }), thing({ collection: "sneakers ", purchase_price: 7000 }), thing({ purchase_price: 100000 }), thing({ collection: "Watches", purchase_price: 2000 })]);
    expect(g.map((x) => [x.name, x.paid, x.worth])).toEqual([
      ["Sneakers", 12000, 10000],
      ["Watches", 2000, 2000],
      ["Other", 100000, 100000],
    ]);
  });
});
