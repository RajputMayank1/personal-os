import { NextResponse, type NextRequest } from "next/server";
import { requireUser } from "@/lib/supabase/server";
import { getEntitlement, gatingOn } from "@/lib/pro";
import { aiEnabled } from "@/lib/ai/provider";
import { understandWithAI } from "@/features/quicklog/actions";
import { writeAiReview } from "@/features/quicklog/review-actions";
import { adjustDay, writeCoachPlan } from "@/features/coach/actions";
import { askCoach } from "@/features/coach/chat-actions";
import { estimateMealAction, lookupBarcode } from "@/features/food/actions";
import { freezeCheckin, setAutoFreeze } from "@/features/streaks/actions";
import { getProfile } from "@/lib/profile";
import { localToday } from "@/lib/calc/dates";
import { buildSlides, defaultYear } from "@/lib/calc/wrapped";
import { firstYear, loadWrapped } from "@/lib/wrapped-data";
import { loadMonthReport } from "@/lib/report-data";
import { shareMetrics, type ShareInput } from "@/lib/calc/share";
import { FREE_WRAPPED_CARDS } from "@/lib/pro-plan";
import { disconnectApp, syncAppNow } from "@/features/connections/actions";

export const dynamic = "force-dynamic";

/**
 * The phone app's way into the few things that need the server: whether you
 * have Pro, the AI helpers, the barcode lookup and streak freezes. It sends
 * the signed-in user's access token (see requireUser), and each call runs the
 * same code as the website's buttons, with the same Pro checks and limits.
 */
export async function POST(
  request: NextRequest,
  { params }: { params: Promise<{ action: string }> },
) {
  if (
    request.headers.get("x-selfstacker-app") !== "1" ||
    !/^Bearer\s+\S+$/i.test(request.headers.get("authorization") ?? "")
  ) {
    return NextResponse.json(
      { ok: false, error: "Sign in first" },
      { status: 401 },
    );
  }
  const { action } = await params;
  const body = (await request.json().catch(() => ({}))) as Record<
    string,
    unknown
  >;
  try {
    switch (action) {
      case "me": {
        const { supabase, user } = await requireUser();
        const e = await getEntitlement(supabase, user);
        return NextResponse.json({
          ok: true,
          pro: e.pro,
          source: e.source,
          gating: gatingOn(),
          ai: aiEnabled(),
          sub: e.sub,
        });
      }
      case "parse":
        return NextResponse.json(
          await understandWithAI(
            String(body.text ?? ""),
            Array.isArray(body.habits) ? body.habits : [],
          ),
        );
      case "voice":
        // A spoken recap of the day, written down by the phone's speech recognizer.
        return NextResponse.json(
          await understandWithAI(
            String(body.text ?? ""),
            Array.isArray(body.habits) ? body.habits : [],
            { spoken: true },
          ),
        );
      case "food": {
        const fd = new FormData();
        fd.set("text", String(body.text ?? ""));
        if (typeof body.image === "string" && body.image) {
          const type = String(body.mediaType ?? "image/jpeg");
          fd.set(
            "photo",
            new File([Buffer.from(body.image, "base64")], "meal", { type }),
          );
        }
        return NextResponse.json(await estimateMealAction(fd));
      }
      case "barcode":
        return NextResponse.json(
          await lookupBarcode(
            String(body.code ?? ""),
            typeof body.format === "string" ? body.format : undefined,
          ),
        );
      case "review":
        return NextResponse.json(await writeAiReview(String(body.end ?? "")));
      case "coach":
        return NextResponse.json(await writeCoachPlan());
      case "chat":
        return NextResponse.json(await askCoach(body));
      case "coach-adjust":
        return NextResponse.json(await adjustDay(body));
      case "freeze":
        return NextResponse.json(await freezeCheckin(String(body.date ?? "")));
      case "auto-freeze":
        return NextResponse.json(await setAutoFreeze(body.on === true));
      case "sync-app":
        return NextResponse.json(await syncAppNow(String(body.provider ?? "")));
      case "disconnect-app":
        return NextResponse.json(
          await disconnectApp(
            String(body.provider ?? ""),
            body.removeWorkouts === true,
          ),
        );
      case "wrapped":
        return NextResponse.json(await wrapped(body));
      case "share":
        return NextResponse.json(await share(body));
      default:
        return NextResponse.json(
          { ok: false, error: "Unknown action" },
          { status: 404 },
        );
    }
  } catch (e) {
    // requireUser redirects to /login when the token is wrong or expired.
    if (
      e &&
      typeof e === "object" &&
      "digest" in e &&
      String((e as { digest: unknown }).digest).startsWith("NEXT_REDIRECT")
    ) {
      return NextResponse.json(
        { ok: false, error: "Sign in again" },
        { status: 401 },
      );
    }
    return NextResponse.json(
      { ok: false, error: "Something went wrong. Please try again." },
      { status: 500 },
    );
  }
}

const ymOf = (d: string) => d.slice(0, 7);
const shiftYm = (ym: string, n: number) => {
  const [y, m] = ym.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1 + n, 1)).toISOString().slice(0, 7);
};

/**
 * Year Wrapped as ready-made cards; the app draws them itself. Free gets the
 * main cards, Pro every card and no SelfStacker mark, as on the website.
 */
async function wrapped(body: Record<string, unknown>) {
  const { supabase, user } = await requireUser();
  const { pro } = await getEntitlement(supabase, user);
  const keep = (slides: ReturnType<typeof buildSlides>) =>
    pro ? slides : slides.filter((s) => FREE_WRAPPED_CARDS.includes(s.id));
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const thisYear = Number(today.slice(0, 4));
  const earliest = await firstYear(supabase, user.id, thisYear);
  const q = Number(body.year);
  const year =
    Number.isInteger(q) && q >= earliest && q <= thisYear
      ? q
      : defaultYear(today);
  const w = await loadWrapped(supabase, user.id, year, profile.timezone, today);
  const plain = buildSlides(w, { habitNames: false });
  const empty =
    w.showedUp === 0 &&
    !w.habits &&
    !w.move &&
    !w.focus &&
    !w.learn &&
    !w.money;
  return {
    ok: true,
    year,
    earliest,
    thisYear,
    partial: w.partial,
    empty,
    hasHabits: Boolean(w.habits),
    slides: keep(plain),
    named: keep(buildSlides(w, { habitNames: true })),
    pro,
    locked: plain.length - keep(plain).length,
    name: profile.display_name?.trim() || null,
  };
}

/** The monthly share card's numbers; the app draws the card itself. */
async function share(body: Record<string, unknown>) {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const q = typeof body.month === "string" ? body.month : "";
  const fallback =
    Number(today.slice(8, 10)) <= 7 ? shiftYm(ymOf(today), -1) : ymOf(today);
  const ym =
    /^\d{4}-(0[1-9]|1[0-2])$/.test(q) && q <= ymOf(today) ? q : fallback;
  const r = await loadMonthReport(
    supabase,
    user.id,
    ym,
    profile.timezone,
    today,
  );
  const partial = ym === ymOf(today);
  const { cur, extras: x } = r;
  const input: ShareInput = {
    days: r.days,
    daysSoFar: partial ? Number(today.slice(8, 10)) : r.days,
    checkins: cur.checkins,
    habitRate: cur.habitRate,
    topStreak: r.topStreak,
    workouts: cur.workouts,
    steps: cur.steps,
    sleepMin: cur.sleepMin,
    mood: cur.mood,
    deepMin: x.focus.deepMin,
    tasksDone: cur.tasksDone,
    goalsDone: x.focus.goalsDone.length,
    pages: x.learning.pages,
    books: x.learning.books.length,
    practiceMin: x.learning.practiceMin,
    trips: x.trips.length,
    earned: cur.earned,
    spent: cur.spent,
  };
  return {
    ok: true,
    month: ym,
    prev: shiftYm(ym, -1),
    next: partial ? null : shiftYm(ym, 1),
    period: r.bounds.label,
    partial,
    input,
    metrics: shareMetrics(input),
    daily: r.daily,
    name: profile.display_name?.trim() || null,
  };
}
