import { describe, expect, it } from "vitest";
import { z } from "zod";
import { aiProvider } from "./provider";
import { toGeminiSchema } from "./schema";

describe("aiProvider", () => {
  it("picks from the keys that are set", () => {
    expect(aiProvider({})).toBeNull();
    expect(aiProvider({ GEMINI_API_KEY: "g" })).toBe("gemini");
    expect(aiProvider({ ANTHROPIC_API_KEY: "a" })).toBe("anthropic");
    expect(aiProvider({ ANTHROPIC_API_KEY: "a", GEMINI_API_KEY: "g" })).toBe("anthropic");
    expect(aiProvider({ ANTHROPIC_API_KEY: "a", GEMINI_API_KEY: "g", AI_PROVIDER: "Gemini" })).toBe("gemini");
    expect(aiProvider({ GEMINI_API_KEY: "g", AI_PROVIDER: "anthropic" })).toBe("gemini");
  });
});

describe("toGeminiSchema", () => {
  it("drops $schema and additionalProperties, keeps order, and marks nullables", () => {
    const s = toGeminiSchema(
      z.toJSONSchema(
        z.object({
          name: z.string().describe("The dish"),
          kind: z.enum(["a", "b"]),
          n: z.number().nullable(),
          items: z.array(z.object({ x: z.boolean() })),
        }),
      ),
    );
    expect(s).toEqual({
      type: "object",
      properties: {
        name: { type: "string", description: "The dish" },
        kind: { type: "string", enum: ["a", "b"] },
        n: { type: "number", nullable: true },
        items: { type: "array", items: { type: "object", properties: { x: { type: "boolean" } }, propertyOrdering: ["x"], required: ["x"] } },
      },
      propertyOrdering: ["name", "kind", "n", "items"],
      required: ["name", "kind", "n", "items"],
    });
  });
});
