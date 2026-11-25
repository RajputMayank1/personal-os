"use client";

import { useSyncExternalStore } from "react";
import { SIZE, layout, type Point, type Skeleton } from "@/lib/fitness/figure";
import type { Exercise } from "@/lib/fitness/exercises";

const fmt = (ps: readonly Point[]) => ps.map(([x, y]) => `${x.toFixed(1)},${y.toFixed(1)}`).join(" ");

const reducedQuery = "(prefers-reduced-motion: reduce)";
const subscribe = (cb: () => void) => {
  const m = window.matchMedia(reducedQuery);
  m.addEventListener("change", cb);
  return () => m.removeEventListener("change", cb);
};
const useReducedMotion = () =>
  useSyncExternalStore(
    subscribe,
    () => window.matchMedia(reducedQuery).matches,
    () => false,
  );

type Part = (s: Skeleton) => Point[];
const PARTS: { key: string; part: Part; far?: boolean }[] = [
  { key: "far-leg", part: (s) => [s.hip, s.knees[1], s.feet[1]], far: true },
  { key: "far-arm", part: (s) => [s.neck, s.elbows[1], s.hands[1]], far: true },
  { key: "torso", part: (s) => [s.hip, s.neck] },
  { key: "near-leg", part: (s) => [s.hip, s.knees[0], s.feet[0]] },
  { key: "near-arm", part: (s) => [s.neck, s.elbows[0], s.hands[0]] },
];

/**
 * An animated stick figure doing the exercise. The figure moves smoothly
 * between the exercise's key poses with SVG animation (no libraries, no video).
 */
export function ExerciseFigure({ exercise, className }: { exercise: Exercise; className?: string }) {
  const reduced = useReducedMotion();
  const frames = layout(exercise.poses);
  // Loop back to the start so the movement is continuous.
  const loop = [...frames, frames[0]];
  const n = loop.length - 1;
  const keyTimes = loop.map((_, i) => (i / n).toFixed(3)).join(";");
  const keySplines = Array(n).fill(".45 0 .55 1").join(";");
  const anim = (attr: string, values: string[]) =>
    reduced || frames.length < 2 ? null : (
      <animate
        attributeName={attr}
        values={values.join(";")}
        keyTimes={keyTimes}
        calcMode="spline"
        keySplines={keySplines}
        dur={`${exercise.loop}s`}
        repeatCount="indefinite"
      />
    );
  const first = frames[0];
  const wallX = Math.min(...frames.flatMap((f) => [f.hip[0], f.neck[0], f.head[0] - 6])) - 3;

  return (
    <svg
      viewBox={`0 0 ${SIZE.w} ${SIZE.h}`}
      role="img"
      aria-label={`Animation: ${exercise.name}`}
      className={className}
      fill="none"
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      <line x1={4} x2={SIZE.w - 4} y1={SIZE.ground + 1.5} y2={SIZE.ground + 1.5} className="stroke-border" strokeWidth={1.5} />
      {exercise.prop === "wall" && (
        <line x1={wallX} x2={wallX} y1={14} y2={SIZE.ground + 1.5} className="stroke-border" strokeWidth={3} />
      )}
      <g className="stroke-accent" strokeWidth={4.5}>
        {PARTS.map(({ key, part, far }) => (
          <polyline key={key} points={fmt(part(first))} opacity={far ? 0.4 : 1}>
            {anim(
              "points",
              loop.map((s) => fmt(part(s))),
            )}
          </polyline>
        ))}
      </g>
      <circle cx={first.head[0]} cy={first.head[1]} r={6} className="fill-accent">
        {anim(
          "cx",
          loop.map((s) => s.head[0].toFixed(1)),
        )}
        {anim(
          "cy",
          loop.map((s) => s.head[1].toFixed(1)),
        )}
      </circle>
    </svg>
  );
}
