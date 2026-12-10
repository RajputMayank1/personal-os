import { NextResponse, type NextRequest } from "next/server";
import { requireUser } from "@/lib/supabase/server";
import { getEntitlement, gatingOn } from "@/lib/pro";
import { aiEnabled } from "@/lib/ai/provider";
import { understandWithAI } from "@/features/quicklog/actions";
import { writeAiReview } from "@/features/quicklog/review-actions";
import { writeCoachPlan } from "@/features/coach/actions";
import { estimateMealAction, lookupBarcode } from "@/features/food/actions";
import { freezeCheckin, setAutoFreeze } from "@/features/streaks/actions";

export const dynamic = "force-dynamic";

/**
 * The phone app's way into the few things that need the server: whether you
 * have Pro, the AI helpers, the barcode lookup and streak freezes. It sends
 * the signed-in user's access token (see requireUser), and each call runs the
 * same code as the website's buttons, with the same Pro checks and limits.
 */
export async function POST(request: NextRequest, { params }: { params: Promise<{ action: string }> }) {
  if (request.headers.get("x-selfstacker-app") !== "1" || !/^Bearer\s+\S+$/i.test(request.headers.get("authorization") ?? "")) {
    return NextResponse.json({ ok: false, error: "Sign in first" }, { status: 401 });
  }
  const { action } = await params;
  const body = (await request.json().catch(() => ({}))) as Record<string, unknown>;
  try {
    switch (action) {
      case "me": {
        const { supabase, user } = await requireUser();
        const e = await getEntitlement(supabase, user);
        return NextResponse.json({ ok: true, pro: e.pro, source: e.source, gating: gatingOn(), ai: aiEnabled(), sub: e.sub });
      }
      case "parse":
        return NextResponse.json(await understandWithAI(String(body.text ?? ""), Array.isArray(body.habits) ? body.habits : []));
      case "food": {
        const fd = new FormData();
        fd.set("text", String(body.text ?? ""));
        if (typeof body.image === "string" && body.image) {
          const type = String(body.mediaType ?? "image/jpeg");
          fd.set("photo", new File([Buffer.from(body.image, "base64")], "meal", { type }));
        }
        return NextResponse.json(await estimateMealAction(fd));
      }
      case "barcode":
        return NextResponse.json(await lookupBarcode(String(body.code ?? ""), typeof body.format === "string" ? body.format : undefined));
      case "review":
        return NextResponse.json(await writeAiReview(String(body.end ?? "")));
      case "coach":
        return NextResponse.json(await writeCoachPlan());
      case "freeze":
        return NextResponse.json(await freezeCheckin(String(body.date ?? "")));
      case "auto-freeze":
        return NextResponse.json(await setAutoFreeze(body.on === true));
      default:
        return NextResponse.json({ ok: false, error: "Unknown action" }, { status: 404 });
    }
  } catch (e) {
    // requireUser redirects to /login when the token is wrong or expired.
    if (e && typeof e === "object" && "digest" in e && String((e as { digest: unknown }).digest).startsWith("NEXT_REDIRECT")) {
      return NextResponse.json({ ok: false, error: "Sign in again" }, { status: 401 });
    }
    return NextResponse.json({ ok: false, error: "Something went wrong. Please try again." }, { status: 500 });
  }
}
