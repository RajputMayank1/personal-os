"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { BrainCircuit, Check, Coffee, Headphones, Lock, Maximize, Minimize, Music, Zap } from "lucide-react";
import { useMutation, withToast } from "@/components/use-mutation";
import { cn } from "@/components/ui";
import { clockText } from "@/lib/calc/productivity";
import { phaseAt, STAGES, type StudySession } from "@/lib/calc/study";
import { finishStudy, markDistracted, recordAway } from "./actions";
import { BEATS, chime, playBeats, playMusic, setVolume, stopSound, TRACKS, type Beat, type Track } from "./sound";

const LINES = [
  "One chapter at a time. Just this one.",
  "Your phone can wait. Your exam can't.",
  "Discomfort now is marks later.",
  "Read it like you'll have to teach it.",
  "Stuck? Write down exactly what you don't get.",
  "Small sessions, every day, beat one big night.",
  "You chose this time. Keep the promise.",
  "Close the loop: finish the question you started.",
];

function notify(title: string, body: string) {
  try {
    if (typeof Notification !== "undefined" && Notification.permission === "granted") new Notification(title, { body, icon: "/icons/icon-192.png", tag: "study" });
  } catch {}
}

function buzz(pattern: number[]) {
  try {
    if (navigator.userActivation?.hasBeenActive) navigator.vibrate?.(pattern);
  } catch {}
}

/** A ring that empties as the time runs down, drawn with a gradient. */
function Ring({ value, kind, children }: { value: number; kind: "focus" | "break" | "done"; children: React.ReactNode }) {
  const r = 120;
  const c = 2 * Math.PI * r;
  const id = `ring-${kind}`;
  return (
    <div className="relative mx-auto aspect-square w-[min(78vw,300px)]">
      <svg viewBox="0 0 280 280" className="size-full -rotate-90" aria-hidden>
        <defs>
          <linearGradient id={id} x1="0" y1="0" x2="1" y2="1">
            {kind === "break" ? (
              <>
                <stop offset="0%" stopColor="#34d399" />
                <stop offset="100%" stopColor="#22d3ee" />
              </>
            ) : (
              <>
                <stop offset="0%" stopColor="#a78bfa" />
                <stop offset="55%" stopColor="#6366f1" />
                <stop offset="100%" stopColor="#ec4899" />
              </>
            )}
          </linearGradient>
        </defs>
        <circle cx="140" cy="140" r={r} fill="none" stroke="rgba(255,255,255,0.08)" strokeWidth="14" />
        <circle
          cx="140"
          cy="140"
          r={r}
          fill="none"
          stroke={`url(#${id})`}
          strokeWidth="14"
          strokeLinecap="round"
          strokeDasharray={c}
          strokeDashoffset={c * (1 - Math.max(0, Math.min(1, value)))}
          className="transition-[stroke-dashoffset] duration-1000 ease-linear"
          style={{ filter: "drop-shadow(0 0 10px rgba(139,92,246,0.45))" }}
        />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center text-center">{children}</div>
    </div>
  );
}

const BREATH = [
  { until: 4, text: "Breathe in" },
  { until: 8, text: "Hold" },
  { until: 14, text: "Breathe out" },
];

export interface LockInfo {
  title: string;
  examName: string | null;
  daysLeft: number | null;
  chapter: { name: string; stage: number } | null;
}

/**
 * Extreme study mode: the whole app is replaced by this screen until the
 * session ends. Counts the times you leave the app, keeps the screen on,
 * plays calm music or binaural beats, guides breathing on breaks, and makes giving up a
 * deliberate 3-second hold.
 */
export function StudyLock({ session, info }: { session: StudySession; info: LockInfo }) {
  const { run, pending } = useMutation();
  const [now, setNow] = useState(() => Date.now());
  const [leaves, setLeaves] = useState(session.leaves);
  const [distractions, setDistractions] = useState(session.distractions);
  const [parked, setParked] = useState<string[]>(session.parked ? session.parked.split("\n") : []);
  const [thought, setThought] = useState("");
  const [awayMsg, setAwayMsg] = useState<string | null>(null);
  const [track, setTrack] = useState<Track>("off");
  const [beat, setBeat] = useState<Beat>("off");
  const [vol, setVol] = useState(0.5);
  const [full, setFull] = useState(false);
  const [hold, setHold] = useState(0);
  const [confirmQuit, setConfirmQuit] = useState(false);

  const start = new Date(session.started_at).getTime();
  const elapsed = Math.max(0, (now - start) / 1000);
  const phase = phaseAt(elapsed, session);
  const phaseRef = useRef(phase.kind);

  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(t);
  }, []);

  // A chime and a buzz when a focus round or break ends.
  useEffect(() => {
    const before = phaseRef.current;
    phaseRef.current = phase.kind;
    if (before === phase.kind) return;
    if (phase.kind === "break") {
      chime();
      buzz([200, 100, 200]);
      if (document.hidden) notify("Break time", "Stand up, drink water, rest your eyes.");
    } else if (phase.kind === "focus") {
      chime(true);
      buzz([120]);
      notify("Back to focus", "Your break is over.");
    } else {
      chime();
      buzz([200, 100, 200, 100, 400]);
      notify("Study session done", "Well done. Open the app to wrap up.");
      stopSound();
    }
  }, [phase.kind]);

  // Leaving the app during a focus round is counted, and a notification calls you back.
  useEffect(() => {
    let hiddenAt = 0;
    let nudge: ReturnType<typeof setTimeout> | undefined;
    const onVis = () => {
      if (document.hidden) {
        if (phaseRef.current !== "focus") return;
        hiddenAt = Date.now();
        nudge = setTimeout(() => notify("Your study session is still running", "Come back and finish what you started."), 15_000);
      } else {
        clearTimeout(nudge);
        if (!hiddenAt) return;
        const sec = (Date.now() - hiddenAt) / 1000;
        hiddenAt = 0;
        if (sec < 3) return;
        setLeaves((n) => n + 1);
        setAwayMsg(`You left for ${clockText(sec)}. Back to it.`);
        recordAway(session.id, sec).catch(() => {});
      }
    };
    document.addEventListener("visibilitychange", onVis);
    return () => {
      document.removeEventListener("visibilitychange", onVis);
      clearTimeout(nudge);
    };
  }, [session.id]);

  useEffect(() => {
    if (!awayMsg) return;
    const t = setTimeout(() => setAwayMsg(null), 8000);
    return () => clearTimeout(t);
  }, [awayMsg]);

  // Keep the screen on, and ask before closing the tab.
  useEffect(() => {
    let lock: WakeLockSentinel | null = null;
    const get = () => {
      if (document.visibilityState === "visible") navigator.wakeLock?.request("screen").then((l) => (lock = l)).catch(() => {});
    };
    get();
    document.addEventListener("visibilitychange", get);
    const warn = (e: BeforeUnloadEvent) => {
      e.preventDefault();
      e.returnValue = "";
    };
    window.addEventListener("beforeunload", warn);
    const onFs = () => setFull(!!document.fullscreenElement);
    document.addEventListener("fullscreenchange", onFs);
    return () => {
      document.removeEventListener("visibilitychange", get);
      window.removeEventListener("beforeunload", warn);
      document.removeEventListener("fullscreenchange", onFs);
      lock?.release().catch(() => {});
      stopSound();
    };
  }, []);

  useEffect(() => {
    if (typeof Notification !== "undefined" && Notification.permission === "default") Notification.requestPermission().catch(() => {});
  }, []);

  // Hold for 3 seconds to give up.
  const holdTimer = useRef<ReturnType<typeof setInterval> | null>(null);
  const startHold = () => {
    if (holdTimer.current) return;
    const t0 = Date.now();
    holdTimer.current = setInterval(() => {
      const p = Math.min(1, (Date.now() - t0) / 3000);
      setHold(p);
      if (p >= 1) {
        endHold();
        setConfirmQuit(true);
        buzz([80]);
      }
    }, 50);
  };
  const endHold = useCallback(() => {
    if (holdTimer.current) clearInterval(holdTimer.current);
    holdTimer.current = null;
    setHold(0);
  }, []);

  const pickTrack = (t: Track) => {
    setTrack(t);
    playMusic(t, vol);
  };
  const pickBeat = (b: Beat) => {
    setBeat(b);
    playBeats(b, vol);
  };
  const chip = (on: boolean) => cn("rounded-full px-3 py-1.5 text-xs", on ? "bg-white text-black" : "bg-white/10 text-white/80 hover:bg-white/20");

  const toggleFull = () => {
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    else document.documentElement.requestFullscreen?.().catch(() => {});
  };

  const park = () => {
    const t = thought.trim();
    if (!t) return;
    setParked((p) => [...p, t]);
    setThought("");
    run(() => markDistracted(session.id, t));
  };

  const line = LINES[Math.floor(elapsed / 120) % LINES.length];
  const phaseTotal = phase.kind === "focus" ? (session.work_min ?? session.planned_min) * 60 : phase.kind === "break" ? session.break_min! * 60 : 1;
  const ringValue = phase.kind === "done" ? 0 : Math.min(phase.left, phaseTotal) / phaseTotal;
  const breath = BREATH.find((b) => elapsed % 14 < b.until)!;

  return (
    <div className="fixed inset-0 z-50 overflow-y-auto bg-[#07060f] text-white">
      <div aria-hidden className="pointer-events-none fixed inset-0 opacity-80" style={{ background: phase.kind === "break" ? "radial-gradient(60% 50% at 50% 30%, rgba(16,185,129,0.25), transparent 70%), radial-gradient(50% 40% at 80% 90%, rgba(34,211,238,0.18), transparent 70%)" : "radial-gradient(60% 50% at 50% 30%, rgba(99,102,241,0.30), transparent 70%), radial-gradient(50% 40% at 85% 90%, rgba(236,72,153,0.18), transparent 70%), radial-gradient(40% 40% at 10% 80%, rgba(139,92,246,0.18), transparent 70%)" }} />
      <div className="relative mx-auto flex min-h-dvh max-w-md flex-col px-5 pb-[calc(1.5rem+env(safe-area-inset-bottom))] pt-[calc(1rem+env(safe-area-inset-top))]">
        <header className="flex items-center justify-between gap-2 text-xs">
          <span className="inline-flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-full bg-white/10 px-2.5 py-1 font-medium" title="Extreme study: the rest of the app is locked">
            <Lock className="size-3.5" /> App locked
          </span>
          <div className="flex min-w-0 items-center gap-2">
            {info.examName && (
              <span className="truncate rounded-full bg-white/10 px-2.5 py-1 text-white/80">
                {info.examName}
                {info.daysLeft != null && info.daysLeft >= 0 && ` · ${info.daysLeft === 0 ? "today" : `${info.daysLeft}d left`}`}
              </span>
            )}
            <button type="button" onClick={toggleFull} aria-label={full ? "Exit full screen" : "Full screen"} className="shrink-0 rounded-full bg-white/10 p-1.5 hover:bg-white/20">
              {full ? <Minimize className="size-3.5" /> : <Maximize className="size-3.5" />}
            </button>
          </div>
        </header>

        {awayMsg && (
          <div role="status" className="mt-3 rounded-xl border border-amber-300/30 bg-amber-400/15 px-3 py-2 text-center text-sm text-amber-100">
            {awayMsg}
          </div>
        )}

        {phase.kind === "done" ? (
          <Finish session={session} info={info} parked={parked} pending={pending} onFinish={(rating, goal_met, stage) => run(withToast(() => finishStudy({ id: session.id, early: false, rating, goal_met, stage })))} />
        ) : confirmQuit ? (
          <div className="my-auto space-y-4 text-center">
            <BrainCircuit className="mx-auto size-10 text-violet-300" />
            <h1 className="text-2xl font-semibold">End this session early?</h1>
            <p className="text-sm text-white/70">You have {clockText(phase.totalLeft)} to go. Ending now marks it as ended early and it won&apos;t count towards your study streak. The focus time so far is still saved.</p>
            <div className="flex flex-col gap-2">
              <button type="button" autoFocus onClick={() => setConfirmQuit(false)} className="h-12 rounded-xl bg-gradient-to-r from-violet-500 to-indigo-500 font-semibold shadow-lg shadow-indigo-500/30">
                Keep studying
              </button>
              <button type="button" disabled={pending} onClick={() => run(withToast(() => finishStudy({ id: session.id, early: true, rating: null, goal_met: null, stage: null })))} className="h-11 rounded-xl text-sm text-white/60 hover:text-white">
                End now
              </button>
            </div>
          </div>
        ) : (
          <>
            <div className="mt-6">
              <Ring value={ringValue} kind={phase.kind}>
                {phase.kind === "break" ? (
                  <>
                    <div className="relative mb-1 flex size-24 items-center justify-center">
                      <span className="absolute inset-0 animate-[breathe_14s_ease-in-out_infinite] rounded-full bg-gradient-to-br from-emerald-400/50 to-cyan-400/40 blur-[1px]" />
                      <Coffee className="relative size-6" />
                    </div>
                    <div className="text-sm font-medium text-emerald-200">{breath.text}</div>
                    <div className="mt-1 text-3xl font-semibold tabular-nums" suppressHydrationWarning>
                      {clockText(phase.left)}
                    </div>
                    <div className="text-xs text-white/60">Break · round {phase.round} of {phase.rounds}</div>
                  </>
                ) : (
                  <>
                    <div className="text-xs font-medium uppercase tracking-[0.2em] text-violet-200/80">Focus</div>
                    <div className="mt-1 text-6xl font-semibold tabular-nums tracking-tight" suppressHydrationWarning>
                      {clockText(phase.left)}
                    </div>
                    {phase.rounds > 1 && <div className="mt-1 text-xs text-white/60">Round {phase.round} of {phase.rounds}</div>}
                  </>
                )}
              </Ring>
              {phase.rounds > 1 && (
                <p className="mt-2 text-center text-xs text-white/50" suppressHydrationWarning>
                  {clockText(phase.totalLeft)} left in the session
                </p>
              )}
            </div>

            <div className="mt-5 text-center">
              <h1 className="text-lg font-semibold leading-snug">{info.title}</h1>
              {session.intent && info.title !== session.intent && <p className="mt-1 text-sm text-white/70">Goal: {session.intent}</p>}
              <p className="mt-2 text-sm italic text-white/50">{phase.kind === "break" ? "Stand up, drink water, look at something far away." : line}</p>
            </div>

            <div className="mt-6 grid grid-cols-2 gap-2">
              <button
                type="button"
                onClick={() => {
                  setDistractions((n) => n + 1);
                  run(() => markDistracted(session.id));
                }}
                className="flex h-12 items-center justify-center gap-1.5 rounded-xl border border-white/10 bg-white/5 text-sm hover:bg-white/10"
              >
                <Zap className="size-4 text-amber-300" /> I got distracted
              </button>
              <div className="flex items-center justify-center gap-3 rounded-xl border border-white/10 bg-white/5 text-xs text-white/70">
                <span>
                  Left app <b className="text-white tabular-nums">{leaves}</b>
                </span>
                <span>
                  Distracted <b className="text-white tabular-nums">{distractions}</b>
                </span>
              </div>
            </div>

            <form
              className="mt-2 flex gap-2"
              onSubmit={(e) => {
                e.preventDefault();
                park();
              }}
            >
              <input
                value={thought}
                onChange={(e) => setThought(e.target.value)}
                maxLength={200}
                placeholder="A thought popped up? Park it here"
                aria-label="Park a thought for later"
                className="h-11 min-w-0 flex-1 rounded-xl border border-white/10 bg-white/5 px-3 text-sm text-white outline-none placeholder:text-white/40 focus:border-violet-400"
              />
              <button type="submit" className="h-11 rounded-xl bg-white/10 px-3 text-sm hover:bg-white/20">
                Park
              </button>
            </form>
            {parked.length > 0 && <p className="mt-1 text-xs text-white/50">{parked.length} parked for after the session</p>}

            <div className="mt-5">
              <div className="mb-2 flex items-center gap-2 text-xs text-white/60">
                <Music className="size-3.5" /> Calm music
              </div>
              <div className="flex flex-wrap gap-1.5" role="radiogroup" aria-label="Calm music">
                {TRACKS.map((t) => (
                  <button key={t.id} type="button" role="radio" aria-checked={track === t.id} onClick={() => pickTrack(t.id)} className={chip(track === t.id)}>
                    {t.label}
                  </button>
                ))}
              </div>

              <div className="mb-2 mt-4 flex items-center gap-2 text-xs text-white/60">
                <Headphones className="size-3.5" /> Binaural beats
              </div>
              <div className="flex flex-wrap gap-1.5" role="radiogroup" aria-label="Binaural beats">
                {BEATS.map((b) => (
                  <button key={b.id} type="button" role="radio" aria-checked={beat === b.id} onClick={() => pickBeat(b.id)} className={chip(beat === b.id)}>
                    {b.label}
                  </button>
                ))}
              </div>
              {beat !== "off" && (
                <p className="mt-1.5 text-xs text-white/50">
                  {BEATS.find((b) => b.id === beat)?.hint}. Use headphones: each ear hears a slightly different tone.
                </p>
              )}

              {(track !== "off" || beat !== "off") && (
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.05}
                  value={vol}
                  onChange={(e) => {
                    setVol(+e.target.value);
                    setVolume(+e.target.value);
                  }}
                  aria-label="Volume"
                  className="mt-3 w-full accent-violet-400"
                />
              )}
            </div>

            <div className="mt-auto pt-8">
              <button
                type="button"
                onPointerDown={startHold}
                onPointerUp={endHold}
                onPointerLeave={endHold}
                onPointerCancel={endHold}
                onKeyDown={(e) => (e.key === " " || e.key === "Enter") && !e.repeat && startHold()}
                onKeyUp={endHold}
                onContextMenu={(e) => e.preventDefault()}
                className="relative h-11 w-full select-none overflow-hidden rounded-xl border border-white/10 text-sm text-white/50 [-webkit-touch-callout:none]"
              >
                <span className="absolute inset-y-0 left-0 bg-rose-500/40" style={{ width: `${hold * 100}%` }} />
                <span className="relative">{hold > 0 ? "Keep holding to give up…" : "Hold 3 seconds to give up"}</span>
              </button>
            </div>
          </>
        )}
      </div>
    </div>
  );
}

function Finish({ session, info, parked, pending, onFinish }: { session: StudySession; info: LockInfo; parked: string[]; pending: boolean; onFinish: (rating: number | null, goal: boolean | null, stage: number | null) => void }) {
  const [rating, setRating] = useState<number | null>(null);
  const [goal, setGoal] = useState<boolean | null>(null);
  const [stage, setStage] = useState<number | null>(null);
  const pill = (on: boolean) => cn("h-11 rounded-xl text-sm transition", on ? "bg-white font-semibold text-black" : "bg-white/10 text-white/80 hover:bg-white/20");
  return (
    <div className="my-auto space-y-5 py-6">
      <div className="text-center">
        <div className="mx-auto mb-3 flex size-16 items-center justify-center rounded-full bg-gradient-to-br from-violet-500 to-pink-500 shadow-lg shadow-pink-500/30">
          <Check className="size-8" />
        </div>
        <h1 className="text-2xl font-semibold">Session complete</h1>
        <p className="mt-1 text-sm text-white/70">{info.title}</p>
      </div>
      <fieldset>
        <legend className="mb-2 text-sm text-white/80">How focused were you?</legend>
        <div className="grid grid-cols-5 gap-1.5">
          {[1, 2, 3, 4, 5].map((n) => (
            <button key={n} type="button" aria-pressed={rating === n} onClick={() => setRating(n)} className={pill(rating === n)}>
              {n}
            </button>
          ))}
        </div>
      </fieldset>
      {session.intent && (
        <fieldset>
          <legend className="mb-2 text-sm text-white/80">Did you get it done? “{session.intent}”</legend>
          <div className="grid grid-cols-2 gap-1.5">
            <button type="button" aria-pressed={goal === true} onClick={() => setGoal(true)} className={pill(goal === true)}>
              Yes
            </button>
            <button type="button" aria-pressed={goal === false} onClick={() => setGoal(false)} className={pill(goal === false)}>
              Not yet
            </button>
          </div>
        </fieldset>
      )}
      {info.chapter && (
        <fieldset>
          <legend className="mb-2 text-sm text-white/80">How far are you with {info.chapter.name}?</legend>
          <div className="grid grid-cols-3 gap-1.5">
            {[1, 2, 3].map((s) => (
              <button key={s} type="button" aria-pressed={stage === s} onClick={() => setStage(stage === s ? null : s)} className={pill(stage === s)}>
                {s === 3 && info.chapter!.stage === 3 ? "Revised again" : STAGES[s].label}
              </button>
            ))}
          </div>
        </fieldset>
      )}
      {parked.length > 0 && (
        <div className="rounded-xl border border-white/10 bg-white/5 p-3">
          <div className="mb-1 text-xs font-medium text-white/60">Thoughts you parked</div>
          <ul className="list-disc space-y-0.5 pl-5 text-sm">
            {parked.map((p, i) => (
              <li key={i}>{p}</li>
            ))}
          </ul>
        </div>
      )}
      <button type="button" disabled={pending} onClick={() => onFinish(rating, goal, stage)} className="h-12 w-full rounded-xl bg-gradient-to-r from-violet-500 via-indigo-500 to-pink-500 font-semibold shadow-lg shadow-indigo-500/30 disabled:opacity-60">
        {pending ? "Saving…" : "Finish and unlock the app"}
      </button>
    </div>
  );
}
