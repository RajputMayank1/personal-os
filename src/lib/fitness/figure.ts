/**
 * A tiny stick-figure model for exercise animations. A pose is a set of joint
 * angles; the figure is drawn from them, and the animation moves between poses.
 *
 * Angles are in degrees, absolute, measured from straight down:
 *   0 = down, 90 = forward (to the right), 180 = up, -90 = backward (left).
 * In "front" view, positive is the figure's left side on screen (to the right).
 */

export type Limb = readonly [upper: number, lower: number];
export type Pose = {
  /** Torso direction from hips to neck. 180 = upright. */
  torso: number;
  /** Head direction from neck; defaults to the torso's. */
  head?: number;
  /** [near, far] arms and legs. */
  arms: readonly [Limb, Limb];
  legs: readonly [Limb, Limb];
  /** Lift off the ground (jumps, calf raises). */
  air?: number;
};

export type Point = readonly [number, number];
export type Skeleton = {
  head: Point;
  neck: Point;
  hip: Point;
  elbows: [Point, Point];
  hands: [Point, Point];
  knees: [Point, Point];
  feet: [Point, Point];
};

export const SIZE = { w: 130, h: 116, ground: 108 } as const;
const LEN = { torso: 30, neck: 9, upperArm: 15, forearm: 14, thigh: 19, shin: 19 } as const;

const dir = (deg: number): Point => {
  const r = (deg * Math.PI) / 180;
  return [Math.sin(r), Math.cos(r)];
};
const step = (p: Point, deg: number, len: number): Point => {
  const [dx, dy] = dir(deg);
  return [p[0] + dx * len, p[1] + dy * len];
};

/** Joint positions for a pose, with the hip at the origin. */
function raw(p: Pose): Skeleton {
  const hip: Point = [0, 0];
  const neck = step(hip, p.torso, LEN.torso);
  const head = step(neck, p.head ?? p.torso, LEN.neck);
  const elbows = p.arms.map(([u]) => step(neck, u, LEN.upperArm)) as [Point, Point];
  const hands = p.arms.map(([, l], i) => step(elbows[i], l, LEN.forearm)) as [Point, Point];
  const knees = p.legs.map(([u]) => step(hip, u, LEN.thigh)) as [Point, Point];
  const feet = p.legs.map(([, l], i) => step(knees[i], l, LEN.shin)) as [Point, Point];
  return { head, neck, hip, elbows, hands, knees, feet };
}

const points = (s: Skeleton): Point[] => [s.head, s.neck, s.hip, ...s.elbows, ...s.hands, ...s.knees, ...s.feet];
const move = (s: Skeleton, dx: number, dy: number): Skeleton => {
  const m = (q: Point): Point => [q[0] + dx, q[1] + dy];
  return {
    head: m(s.head),
    neck: m(s.neck),
    hip: m(s.hip),
    elbows: s.elbows.map(m) as [Point, Point],
    hands: s.hands.map(m) as [Point, Point],
    knees: s.knees.map(m) as [Point, Point],
    feet: s.feet.map(m) as [Point, Point],
  };
};

/**
 * Lays out every pose of an exercise: each pose rests on the ground (its lowest
 * point touches it, minus any lift), and the whole movement is centred
 * horizontally using one shared shift, so the figure doesn't slide around.
 */
export function layout(poses: readonly Pose[]): Skeleton[] {
  const HEAD_R = 6;
  const grounded = poses.map((p) => {
    const s = raw(p);
    const lowest = Math.max(...points(s).map((q) => q[1]), s.head[1] + HEAD_R);
    return move(s, 0, SIZE.ground - lowest - (p.air ?? 0));
  });
  const xs = grounded.flatMap((s) => [...points(s).map((q) => q[0]), s.head[0] - HEAD_R, s.head[0] + HEAD_R]);
  const dx = SIZE.w / 2 - (Math.min(...xs) + Math.max(...xs)) / 2;
  return grounded.map((s) => move(s, dx, 0));
}
