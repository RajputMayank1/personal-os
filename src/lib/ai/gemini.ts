import "server-only";
import { z } from "zod";
import { toGeminiSchema } from "./schema";

/**
 * Google Gemini, as a free alternative to Claude for the optional AI features.
 * Used when GEMINI_API_KEY is set (a key from aistudio.google.com) and no
 * ANTHROPIC_API_KEY is. Plain fetch, so there's no extra dependency.
 *
 * GEMINI_MODEL picks the model. Without it the app tries Google's Flash models
 * in turn: each has its own free-tier limits, and a preview model behind the
 * "latest" alias can have little or no free quota, so when one says it's out
 * of quota (429), overloaded (503) or gone (404), the next one is tried. The
 * one that worked is remembered until the server restarts.
 */
const DEFAULT_MODELS = ["gemini-2.5-flash", "gemini-flash-latest", "gemini-2.5-flash-lite", "gemini-flash-lite-latest", "gemini-2.0-flash"];
const models = () => {
  const own = process.env.GEMINI_MODEL?.trim();
  const list = own ? [own, ...DEFAULT_MODELS.filter((m) => m !== own)] : DEFAULT_MODELS;
  return working && list.includes(working) ? [working, ...list.filter((m) => m !== working)] : list;
};
let working: string | null = null;
// GEMINI_BASE_URL is only for local tests against a stand-in server.
const URL = (model: string) => `${process.env.GEMINI_BASE_URL || "https://generativelanguage.googleapis.com"}/v1beta/models/${encodeURIComponent(model)}:generateContent`;

export type GeminiPart = { text: string } | { inline_data: { mime_type: string; data: string } };
/** busy: overloaded, try in a minute. quota: the key's free limit is used up. key: the key was refused. */
export type GeminiFailure = "busy" | "quota" | "key" | "blocked" | "failed";
export type GeminiResult<T> = { ok: true; data: T } | { ok: false; reason: GeminiFailure };
type CallResult = { ok: true; text: string } | { ok: false; reason: GeminiFailure };

/** Tries each model until one answers; returns the most telling failure otherwise. */
async function call(body: Record<string, unknown>): Promise<CallResult> {
  let last: CallResult = { ok: false, reason: "failed" };
  for (const model of models()) {
    const r = await callModel(model, body);
    if (r.ok) {
      working = model;
      return r;
    }
    // Keep the failure that says the most: busy (worth retrying) over quota over anything else.
    const rank = (x: CallResult) => (x.ok ? 3 : x.reason === "busy" ? 2 : x.reason === "quota" ? 1 : 0);
    if (rank(r) >= rank(last)) last = r;
    // Only quota, overload and unknown-model failures are worth trying another model for.
    if (r.reason !== "busy" && r.reason !== "quota" && r.reason !== "failed") return r;
  }
  return last;
}

async function callModel(model: string, body: Record<string, unknown>): Promise<CallResult> {
  let res: Response;
  try {
    res = await fetch(URL(model), {
      method: "POST",
      headers: { "content-type": "application/json", "x-goog-api-key": process.env.GEMINI_API_KEY ?? "" },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(45_000),
    });
  } catch (e) {
    console.error("Gemini request failed:", e instanceof Error ? e.message : e);
    return { ok: false, reason: "failed" };
  }
  if (!res.ok) {
    const detail = (await res.text().catch(() => "")).slice(0, 600);
    console.error(`Gemini ${model} error:`, res.status, detail);
    if (res.status === 429) return { ok: false, reason: /quota|exhausted/i.test(detail) ? "quota" : "busy" };
    if (res.status === 503 || res.status === 500) return { ok: false, reason: "busy" };
    if (res.status === 400 && /API_KEY_INVALID|API key not valid/i.test(detail)) return { ok: false, reason: "key" };
    if (res.status === 403) return { ok: false, reason: "key" };
    return { ok: false, reason: "failed" };
  }
  const json = (await res.json()) as { promptFeedback?: { blockReason?: string }; candidates?: { finishReason?: string; content?: { parts?: { text?: string }[] } }[] };
  const c = json.candidates?.[0];
  if (json.promptFeedback?.blockReason || !c || c.finishReason === "SAFETY" || c.finishReason === "PROHIBITED_CONTENT") return { ok: false, reason: "blocked" };
  const text = (c.content?.parts ?? []).map((p) => p.text ?? "").join("").trim();
  return text ? { ok: true, text } : { ok: false, reason: "failed" };
}

/** What to tell the person when Gemini didn't answer. */
export function geminiMessage(reason: GeminiFailure): string {
  switch (reason) {
    case "busy":
      return "Gemini is busy right now. Try again in a minute.";
    case "quota":
      return "The free Gemini limit is used up for now. It resets each day, so try again later.";
    case "key":
      return "Gemini didn't accept the API key. Check GEMINI_API_KEY in Vercel.";
    default:
      return "";
  }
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
