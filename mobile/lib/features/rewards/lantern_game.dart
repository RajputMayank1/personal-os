import 'dart:math' as math;
import 'dart:ui';

/// Lantern Lift: the reward for finishing the day's goals. Paper lanterns
/// drift up a night sky; tap one to light it and it floats off to become a
/// star. Quick taps build a combo, gold lanterns are worth more and blossom
/// lanterns add time. When the clock runs out, the stars you lit make
/// tonight's sky.
///
/// Positions are 0–1 across and down the play area, so the rules don't
/// depend on the screen; [size] is only for hit testing.
enum LanternKind { paper, gold, blossom }

class Lantern {
  Lantern(this.id, this.x, this.y, this.speed, this.phase, this.kind);
  final int id;
  double x, y;
  final double speed, phase;
  final LanternKind kind;
  double? litAt;
  bool get lit => litAt != null;

  int get points => switch (kind) { LanternKind.gold => 30, LanternKind.blossom => 10, LanternKind.paper => 10 };
}

class Spark {
  Spark(this.x, this.y, this.vx, this.vy, this.born, this.gold);
  double x, y;
  final double vx, vy, born;
  final bool gold;
}

class Star {
  const Star(this.x, this.y, this.gold, this.at);
  final double x, y;
  final bool gold;
  final double at;
}

class LanternGame {
  LanternGame({math.Random? rng, this.duration = 30}) : _rng = rng ?? math.Random();

  final math.Random _rng;
  double duration;
  Size size = const Size(360, 640);

  double time = 0;
  int score = 0;
  int combo = 0;
  int bestCombo = 0;
  int lanternsLit = 0;
  int missed = 0;
  double _lastHit = -10;
  double _spawnIn = 0.3;
  int _ids = 0;
  final lanterns = <Lantern>[];
  final sparks = <Spark>[];
  final stars = <Star>[];

  static const comboWindow = 1.3;
  static const maxMultiplier = 5;

  /// A lantern's radius, as a share of the play area's width.
  static const radius = 0.075;

  bool get over => time >= duration;
  double get left => math.max(0, duration - time);
  int get multiplier => math.min(maxMultiplier, 1 + combo ~/ 3);
  bool get comboLive => time - _lastHit < comboWindow && combo > 0;

  /// Faster, busier lanterns as the round goes on.
  double get _pace => (time / 30).clamp(0.0, 1.0);

  void _spawn() {
    final roll = _rng.nextDouble();
    final kind = roll < 0.10 ? LanternKind.gold : (roll < 0.16 ? LanternKind.blossom : LanternKind.paper);
    final speed = (0.13 + _rng.nextDouble() * 0.08 + _pace * 0.08) * (kind == LanternKind.gold ? 1.35 : 1);
    lanterns.add(Lantern(_ids++, 0.12 + _rng.nextDouble() * 0.76, 1.12, speed, _rng.nextDouble() * math.pi * 2, kind));
  }

  /// Where a lantern is drawn this frame (it sways as it rises).
  Offset posOf(Lantern l) => Offset(l.x + math.sin(time * 1.6 + l.phase) * 0.035, l.y);

  void tick(double dt) {
    if (over) return;
    dt = dt.clamp(0, 0.1);
    time += dt;
    _spawnIn -= dt;
    if (_spawnIn <= 0) {
      _spawn();
      _spawnIn = 0.85 - _pace * 0.4 + _rng.nextDouble() * 0.25;
    }
    for (final l in lanterns) {
      l.y -= (l.lit ? l.speed * 3.2 : l.speed) * dt;
    }
    lanterns.removeWhere((l) {
      if (l.y > -0.15) return false;
      if (!l.lit) {
        missed++;
        combo = 0;
      }
      return true;
    });
    if (!comboLive) combo = 0;
    for (final s in sparks) {
      s.x += s.vx * dt;
      s.y += s.vy * dt;
    }
    sparks.removeWhere((s) => time - s.born > 0.9);
  }

  /// A tap at [p] in pixels. Lights the nearest lantern under it and returns
  /// the points scored, or null for a miss.
  int? tap(Offset p) {
    if (over) return null;
    final r = radius * size.width * 1.35; // a little forgiving
    Lantern? hit;
    var best = double.infinity;
    for (final l in lanterns) {
      if (l.lit) continue;
      final c = posOf(l);
      final d = (Offset(c.dx * size.width, c.dy * size.height) - p).distance;
      if (d < r && d < best) {
        best = d;
        hit = l;
      }
    }
    if (hit == null) return null;
    hit.litAt = time;
    combo = time - _lastHit < comboWindow ? combo + 1 : 1;
    bestCombo = math.max(bestCombo, combo);
    _lastHit = time;
    lanternsLit++;
    if (hit.kind == LanternKind.blossom) duration += 2;
    final pts = hit.points * multiplier;
    score += pts;
    final c = posOf(hit);
    final gold = hit.kind == LanternKind.gold;
    for (var i = 0; i < 14; i++) {
      final a = i / 14 * math.pi * 2 + _rng.nextDouble() * 0.3;
      final v = 0.12 + _rng.nextDouble() * 0.18;
      sparks.add(Spark(c.dx, c.dy, math.cos(a) * v, math.sin(a) * v * size.width / size.height, time, gold));
    }
    stars.add(Star(0.08 + _rng.nextDouble() * 0.84, 0.06 + _rng.nextDouble() * 0.34, gold, time));
    return pts;
  }
}
