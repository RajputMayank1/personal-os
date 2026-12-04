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

describe("note links and markdown", () => {
  const n = (id: string, title: string | null, body = "", archived = false) => ({ id, title, body, items: null, archived });
  it("finds [[links]] once each", async () => {
    const { wikiLinks } = await import("./notes");
    expect(wikiLinks("See [[Gift ideas]] and [[gift  IDEAS]], also [[Trip plan|the trip]]. Not [[]] or [x]")).toEqual(["Gift ideas", "Trip plan"]);
  });
  it("resolves titles and backlinks", async () => {
    const { backlinks, findByTitle } = await import("./notes");
    const notes = [n("a", "Gift ideas"), n("b", "Riya", "Birthday: see [[gift ideas]]"), n("c", "Old", "[[Gift ideas]]", true), n("d", "Gift ideas", "", true)];
    expect(findByTitle(notes, " GIFT ideas ")?.id).toBe("a");
    expect(backlinks(notes[0], notes).map((x) => x.id)).toEqual(["b", "c"]);
    expect(backlinks(n("z", null), notes)).toEqual([]);
  });
  it("splits inline markdown", async () => {
    const { inlineMarkdown } = await import("./notes");
    expect(inlineMarkdown("a **b** *c* `d` [e](https://x.y) [[F|g]] snake_case_word")).toEqual([
      { t: "text", v: "a " },
      { t: "bold", v: "b" },
      { t: "text", v: " " },
      { t: "italic", v: "c" },
      { t: "text", v: " " },
      { t: "code", v: "d" },
      { t: "text", v: " " },
      { t: "link", v: "e", href: "https://x.y" },
      { t: "text", v: " " },
      { t: "wiki", v: "g", target: "F" },
      { t: "text", v: " snake_case_word" },
    ]);
    expect(inlineMarkdown("[bad](javascript:alert(1))")).toEqual([{ t: "text", v: "[bad](javascript:alert(1))" }]);
  });
  it("splits blocks", async () => {
    const { markdownBlocks } = await import("./notes");
    expect(markdownBlocks("# Title\n- one\n- [x] done\n1. first\n> quote\n\ntext")).toEqual([
      { t: "h", level: 1, v: "Title" },
      { t: "li", v: "one" },
      { t: "li", v: "done", done: true },
      { t: "li", v: "first" },
      { t: "quote", v: "quote" },
      { t: "gap" },
      { t: "p", v: "text" },
    ]);
  });
});
