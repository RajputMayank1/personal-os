import { describe, expect, it } from "vitest";
import { allLabels, filterNotes, isEmptyNote, itemsToText, parseLabels, textToItems } from "./notes";

const n = (title: string | null, body: string | null, labels: string[] = [], items: { text: string; done: boolean }[] | null = null) => ({ title, body, labels, items });

describe("notes", () => {
  it("parses labels without duplicates", () => {
    expect(parseLabels("work, ideas ,Work, #home,,")).toEqual(["work", "ideas", "home"]);
  });
  it("counts labels, most used first", () => {
    expect(allLabels([n(null, "a", ["b", "a"]), n(null, "b", ["a"])])).toEqual(["a", "b"]);
  });
  it("searches titles, text, checklist items and labels, every word", () => {
    const notes = [n("Groceries", null, [], [{ text: "Oat milk", done: false }]), n("Idea", "Habit app with streaks", ["work"]), n(null, "Call mum", ["family"])];
    expect(filterNotes(notes, "milk")).toHaveLength(1);
    expect(filterNotes(notes, "app streaks")).toHaveLength(1);
    expect(filterNotes(notes, "app mum")).toHaveLength(0);
    expect(filterNotes(notes, "", "family")[0].body).toBe("Call mum");
    expect(filterNotes(notes, "FAMILY")).toHaveLength(1);
  });
  it("turns lines into a checklist and back", () => {
    expect(textToItems("- [x] Milk\n- Eggs\n\n[ ] Bread\n")).toEqual([
      { text: "Milk", done: true },
      { text: "Eggs", done: false },
      { text: "Bread", done: false },
    ]);
    expect(itemsToText([{ text: "a", done: true }, { text: "b", done: false }])).toBe("a\nb");
  });
  it("knows an empty note", () => {
    expect(isEmptyNote(n(" ", "", [], [{ text: " ", done: false }]))).toBe(true);
    expect(isEmptyNote(n(null, null, [], [{ text: "x", done: false }]))).toBe(false);
  });
});
