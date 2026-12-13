import 'dart:math' as math;

/// A tiny stick-figure model for exercise animations. A pose is a set of joint
/// angles; the figure is drawn from them, and the animation moves between poses.
///
/// Angles are in degrees, absolute, measured from straight down:
/// 0 = down, 90 = forward (to the right), 180 = up, -90 = backward (left).
typedef Limb = (num, num);

class Pose {
  const Pose({required this.torso, this.head, required this.arms, required this.legs, this.air = 0});
  final num torso;
  final num? head;
  final (Limb, Limb) arms, legs;
  final num air;
}

class Dose {
  const Dose({required this.sets, this.reps, this.seconds, this.perSide = false});
  final int sets;
  final int? reps, seconds;
  final bool perSide;
}

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.area,
    required this.view,
    required this.poses,
    required this.loop,
    this.prop,
    this.place = 'home',
    this.kit,
    required this.role,
    required this.goals,
    required this.levels,
    required this.dose,
    required this.steps,
    required this.tip,
  });
  final String id, name, area, view, role, tip;
  final List<Pose> poses;
  final double loop;
  /// What to draw with the figure: 'wall', or gym kit joined by '+', such as
  /// 'bench+barbell' or 'cable-high'.
  final String? prop;

  /// 'home' (no equipment) or 'gym'. Home warm-ups and stretches suit the gym too.
  final String place;

  /// The equipment a gym exercise needs, shown on its card: "Barbell and bench".
  final String? kit;
  final List<String> goals, levels, steps;

  bool has(String p) => prop?.split('+').contains(p) ?? false;
  final Map<String, Dose> dose;
}

typedef Pt = (double, double);

class Skeleton {
  Skeleton(this.head, this.neck, this.hip, this.elbows, this.hands, this.knees, this.feet);
  final Pt head, neck, hip;
  final List<Pt> elbows, hands, knees, feet;

  List<Pt> get points => [head, neck, hip, ...elbows, ...hands, ...knees, ...feet];

  Skeleton move(double dx, double dy) {
    Pt m(Pt q) => (q.$1 + dx, q.$2 + dy);
    return Skeleton(m(head), m(neck), m(hip), elbows.map(m).toList(), hands.map(m).toList(), knees.map(m).toList(), feet.map(m).toList());
  }

  /// Linear blend towards [o] by [t].
  Skeleton lerp(Skeleton o, double t) {
    Pt l(Pt a, Pt b) => (a.$1 + (b.$1 - a.$1) * t, a.$2 + (b.$2 - a.$2) * t);
    List<Pt> ls(List<Pt> a, List<Pt> b) => [for (var i = 0; i < a.length; i++) l(a[i], b[i])];
    return Skeleton(l(head, o.head), l(neck, o.neck), l(hip, o.hip), ls(elbows, o.elbows), ls(hands, o.hands), ls(knees, o.knees), ls(feet, o.feet));
  }
}

const figureW = 130.0, figureH = 116.0, figureGround = 108.0;
const _torso = 30.0, _neck = 9.0, _upperArm = 15.0, _forearm = 14.0, _thigh = 19.0, _shin = 19.0;

Pt _step(Pt p, num deg, double len) {
  final r = deg * math.pi / 180;
  return (p.$1 + math.sin(r) * len, p.$2 + math.cos(r) * len);
}

Skeleton _raw(Pose p) {
  const hip = (0.0, 0.0);
  final neck = _step(hip, p.torso, _torso);
  final head = _step(neck, p.head ?? p.torso, _neck);
  final arms = [p.arms.$1, p.arms.$2], legs = [p.legs.$1, p.legs.$2];
  final elbows = [for (final a in arms) _step(neck, a.$1, _upperArm)];
  final hands = [for (var i = 0; i < 2; i++) _step(elbows[i], arms[i].$2, _forearm)];
  final knees = [for (final l in legs) _step(hip, l.$1, _thigh)];
  final feet = [for (var i = 0; i < 2; i++) _step(knees[i], legs[i].$2, _shin)];
  return Skeleton(head, neck, hip, elbows, hands, knees, feet);
}

/// Lays out every pose of an exercise: each pose rests on the ground, and the
/// whole movement is centred with one shared shift, so the figure doesn't slide.
List<Skeleton> layoutPoses(List<Pose> poses) {
  const headR = 6.0;
  final grounded = [
    for (final p in poses)
      () {
        final s = _raw(p);
        final lowest = [...s.points.map((q) => q.$2), s.head.$2 + headR].reduce(math.max);
        return s.move(0, figureGround - lowest - p.air);
      }()
  ];
  final xs = [for (final s in grounded) ...s.points.map((q) => q.$1), for (final s in grounded) ...[s.head.$1 - headR, s.head.$1 + headR]];
  final dx = figureW / 2 - (xs.reduce(math.min) + xs.reduce(math.max)) / 2;
  return [for (final s in grounded) s.move(dx, 0)];
}
