/**
 * Which AI the optional features use, picked from the keys set on the server:
 * Claude when ANTHROPIC_API_KEY is set, otherwise Gemini when GEMINI_API_KEY is
 * set, otherwise none (the app works without AI). AI_PROVIDER=gemini or
 * AI_PROVIDER=anthropic forces one when both keys are set.
 */
export type AiProvider = "anthropic" | "gemini";

export function aiProvider(env: Record<string, string | undefined> = process.env): AiProvider | null {
  const anthropic = Boolean(env.ANTHROPIC_API_KEY);
  const gemini = Boolean(env.GEMINI_API_KEY);
  const want = env.AI_PROVIDER?.trim().toLowerCase();
  if (want === "gemini" && gemini) return "gemini";
  if (want === "anthropic" && anthropic) return "anthropic";
  if (anthropic) return "anthropic";
  if (gemini) return "gemini";
  return null;
}

export const aiEnabled = () => aiProvider() !== null;
