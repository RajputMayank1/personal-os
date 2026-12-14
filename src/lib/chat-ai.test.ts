import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
const { splitReply } = await import("./chat-ai");

describe("splitReply", () => {
  it("pulls the follow-up chips out of the answer", () => {
    const r = splitReply("You slept 6h 40m on average.\nTry lights out by 11.\n>> Why is my mood low?\n>>What helps sleep?\n>> Plan my week");
    expect(r.reply).toBe("You slept 6h 40m on average.\nTry lights out by 11.");
    expect(r.suggestions).toEqual(["Why is my mood low?", "What helps sleep?", "Plan my week"]);
  });

  it("keeps at most three and drops empty ones", () => {
    const r = splitReply("Fine.\n>> a\n>>\n>> b\n>> c\n>> d");
    expect(r.suggestions).toEqual(["a", "b", "c"]);
  });

  it("works with no chips", () => {
    expect(splitReply("Just this.")).toEqual({ reply: "Just this.", suggestions: [] });
  });
});
