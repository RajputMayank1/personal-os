import "server-only";
import { z } from "zod";
import { toGeminiSchema } from "./schema";

/**
 * Google Gemini, as a free alternative to Claude for the optional AI features.
 * Used when GEMINI_API_KEY is set (a key from aistudio.google.com) and no
 * ANTHROPIC_API_KEY is. Plain fetch, so there's no extra dependency.
 *
 * GEMINI_MODEL picks the model. The default "gemini-flash-latest" always points
 * at Google's current Flash model, which the free tier covers.
 */
const MODEL = () => process.env.GEMINI_MODEL || "gemini-flash-latest";
// GEMINI_BASE_URL is only for local tests against a stand-in server.
const URL = (model: string) => `${process.env.GEMINI_BASE_URL || "https://generativelanguage.googleapis.com"}/v1beta/models/${encodeURIComponent(model)}:generateContent`;

export type GeminiPart = { text: string } | { inline_data: { mime_type: string; data: string } };
export type GeminiResult<T> = { ok: true; data: T } | { ok: false; reason: "busy" | "blocked" | "failed" };

async function call(body: Record<string, unknown>): Promise<{ ok: true; text: string } | { ok: false; reason: "busy" | "blocked" | "failed" }> {
  let res: Response;
  try {
    res = await fetch(URL(MODEL()), {
      method: "POST",
      headers: { "content-type": "application/json", "x-goog-api-key": process.env.GEMINI_API_KEY ?? "" },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(45_000),
    });
  } catch (e) {
    console.error("Gemini request failed:", e instanceof Error ? e.message : e);
    return { ok: false, reason: "failed" };
  }
  if (res.status === 429 || res.status === 503) return { ok: false, reason: "busy" };
  if (!res.ok) {
    console.error("Gemini error:", res.status, (await res.text().catch(() => "")).slice(0, 500));
    return { ok: false, reason: "failed" };
  }
  const json = (await res.json()) as { promptFeedback?: { blockReason?: string }; candidates?: { finishReason?: string; content?: { parts?: { text?: string }[] } }[] };
  const c = json.candidates?.[0];
  if (json.promptFeedback?.blockReason || !c || c.finishReason === "SAFETY" || c.finishReason === "PROHIBITED_CONTENT") return { ok: false, reason: "blocked" };
  const text = (c.content?.parts ?? []).map((p) => p.text ?? "").join("").trim();
  return text ? { ok: true, text } : { ok: false, reason: "failed" };
}

/** Asks for JSON matching the schema, and checks the answer against it. */
export async function geminiJson<T>(schema: z.ZodType<T>, system: string, parts: GeminiPart[]): Promise<GeminiResult<T>> {
  const r = await call({
    systemInstruction: { parts: [{ text: system }] },
    contents: [{ role: "user", parts }],
    generationConfig: { responseMimeType: "application/json", responseSchema: toGeminiSchema(z.toJSONSchema(schema)), temperature: 0.2 },
  });
  if (!r.ok) return r;
  try {
    const parsed = schema.safeParse(JSON.parse(r.text));
    if (parsed.success) return { ok: true, data: parsed.data };
    console.error("Gemini answer didn't match the schema:", parsed.error.issues[0]);
  } catch {
    console.error("Gemini answer wasn't JSON");
  }
  return { ok: false, reason: "failed" };
}

/** Plain text answer. */
export async function geminiText(system: string, text: string): Promise<GeminiResult<string>> {
  const r = await call({ systemInstruction: { parts: [{ text: system }] }, contents: [{ role: "user", parts: [{ text }] }], generationConfig: { temperature: 0.7 } });
  return r.ok ? { ok: true, data: r.text } : r;
}
