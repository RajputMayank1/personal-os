import "server-only";
import Anthropic from "@anthropic-ai/sdk";
import { aiProvider } from "@/lib/ai/provider";
import { geminiMessage, geminiText } from "@/lib/ai/gemini";

export type ChatTurn = { role: "user" | "coach"; text: string };
export type ChatAiResult = { ok: true; reply: string; suggestions: string[] } | { ok: false; error: string };

const SYSTEM = `You are the coach inside SelfStacker, a personal tracker. The person asks you questions about their own life and numbers: sleep, mood, habits, focus, money, food and goals. Below the rules are their facts: a weekly life score (0-100) from six areas, how this week compares with last, patterns from their last 90 days, their goals, habits and budgets. Most users are in India.

- Answer in 2 to 5 short sentences, warm and plain, addressed to "you". Quote their numbers when they help; never invent any.
- When they ask what to do, give one or two small, specific steps they could start today.
- Say "tends to" or "is linked with", never that one thing causes another.
- No medical, diagnostic or investment advice. If they mention very low mood or harming themselves, kindly suggest talking to someone they trust or a professional helpline.
- No emoji, no markdown, no lists.
- After your answer, on new lines, write exactly three short follow-up questions they might ask next, each on its own line starting with ">> ". Each under 40 characters.`;

/** Splits the model's text into the answer and up to three follow-up chips. */
export function splitReply(raw: string): { reply: string; suggestions: string[] } {
  const lines = raw.split("\n");
  const suggestions = lines
    .filter((l) => l.trim().startsWith(">>"))
    .map((l) => l.trim().replace(/^>>\s*/, "").trim())
    .filter((s) => s.length > 0 && s.length <= 60)
    .slice(0, 3);
  const reply = lines
    .filter((l) => !l.trim().startsWith(">>"))
    .join("\n")
    .trim();
  return { reply, suggestions };
}

/** One coach reply to the conversation so far, grounded in the person's facts (numbers only, never journal text). */
export async function aiChat(facts: string, turns: ChatTurn[]): Promise<ChatAiResult> {
  const provider = aiProvider();
  if (!provider) return { ok: false, error: "AI isn't set up" };
  const system = `${SYSTEM}\n\nTheir facts:\n${facts}`;
  const fail = (msg?: string): ChatAiResult => ({ ok: false, error: msg || "The coach couldn't answer right now. Please try again." });
  let text: string;
  if (provider === "gemini") {
    const transcript = turns.map((t) => `${t.role === "user" ? "Them" : "You"}: ${t.text}`).join("\n\n");
    const r = await geminiText(system, `${transcript}\n\nYou:`);
    if (!r.ok) return fail(geminiMessage(r.reason));
    text = r.data;
  } else {
    try {
      const res = await new Anthropic({ timeout: 60_000, maxRetries: 1 }).messages.create({
        model: process.env.AI_MODEL || "claude-opus-5-5",
        max_tokens: 800,
        system,
        messages: turns.map((t) => ({ role: t.role === "user" ? ("user" as const) : ("assistant" as const), content: t.text })),
      });
      if (res.stop_reason === "refusal") return fail();
      text = res.content.map((b) => (b.type === "text" ? b.text : "")).join("");
    } catch (e) {
      console.error("Coach chat failed:", e instanceof Error ? e.message : e);
      return fail();
    }
  }
  const { reply, suggestions } = splitReply(text);
  return reply ? { ok: true, reply, suggestions } : fail();
}
