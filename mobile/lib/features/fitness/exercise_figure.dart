import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'figure.dart';

/// An animated stick figure doing the exercise, easing between its key poses.
class ExerciseFigure extends StatefulWidget {
  const ExerciseFigure({super.key, required this.exercise, this.width = 96, this.height = 80, this.still});
  final Exercise exercise;
  final double width, height;

  /// Draw one moment of the loop (0 to 1) without moving, for thumbnails.
  final double? still;

  @override
  State<ExerciseFigure> createState() => _ExerciseFigureState();
}

class _ExerciseFigureState extends State<ExerciseFigure> with SingleTickerProviderStateMixin {
  late List<Skeleton> _frames = layoutPoses(widget.exercise.poses);
  late final AnimationController _c = AnimationController(vsync: this, duration: _loop);

  Duration get _loop => Duration(milliseconds: (widget.exercise.loop * 1000).round());

  // A list can hand this figure a different exercise (switching home and gym).
  @override
  void didUpdateWidget(ExerciseFigure old) {
    super.didUpdateWidget(old);
    if (old.exercise.id == widget.exercise.id) return;
    _frames = layoutPoses(widget.exercise.poses);
    _c.duration = _loop;
    if (_c.isAnimating) _c.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = widget.still != null || MediaQuery.of(context).disableAnimations || _frames.length < 2;
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Skeleton _at(double t) {
    final n = _frames.length;
    if (n < 2) return _frames.first;
    final x = t * n;
    final i = x.floor() % n;
    final f = x - x.floor();
    // Ease in and out between key poses, like the web's spline timing.
    final e = Curves.easeInOutCubic.transform(f);
    return _frames[i].lerp(_frames[(i + 1) % n], e);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final wallX = _frames.expand((f) => [f.hip.$1, f.neck.$1, f.head.$1 - 6]).reduce(math.min) - 3;
    final kit = widget.exercise.prop == null || widget.exercise.prop == 'wall' ? null : GymKit.of(widget.exercise, _frames);
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.accent.withValues(alpha: 0.08), p.surface2.withValues(alpha: 0.5)]),
      ),
      // Its own layer, so the figure moving doesn't repaint the card around it.
      child: RepaintBoundary(
        child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          painter: _FigurePainter(_at(widget.still ?? _c.value), p.accent, p.border, widget.exercise.prop == 'wall' ? wallX : null, kit, p.muted),
        ),
        ),
      ),
    );
  }
}

class _FigurePainter extends CustomPainter {
  _FigurePainter(this.s, this.color, this.line, this.wallX, this.kit, this.kitColor);
  final Skeleton s;
  final Color color, line, kitColor;
  final double? wallX;
  final GymKit? kit;

  @override
  void paint(Canvas canvas, Size size) {
    final k = math.min(size.width / figureW, size.height / figureH);
    canvas.translate((size.width - figureW * k) / 2, (size.height - figureH * k) / 2);
    canvas.scale(k);
    final ground = Paint()
      ..color = line
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(4, figureGround + 1.5), const Offset(figureW - 4, figureGround + 1.5), ground);
    if (wallX != null) canvas.drawLine(Offset(wallX!, 14), Offset(wallX!, figureGround + 1.5), ground..strokeWidth = 3);
    kit?.paintBehind(canvas, s, kitColor);
    Paint limb(double a) => Paint()
      ..color = color.withValues(alpha: a)
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    void poly(List<Pt> pts, double a) {
      final path = Path()..moveTo(pts.first.$1, pts.first.$2);
      for (final q in pts.skip(1)) {
        path.lineTo(q.$1, q.$2);
      }
      canvas.drawPath(path, limb(a));
    }

    poly([s.hip, s.knees[1], s.feet[1]], 0.4);
    poly([s.neck, s.elbows[1], s.hands[1]], 0.4);
    poly([s.hip, s.neck], 1);
    poly([s.hip, s.knees[0], s.feet[0]], 1);
    poly([s.neck, s.elbows[0], s.hands[0]], 1);
    canvas.drawCircle(Offset(s.head.$1, s.head.$2), 6, Paint()..color = color);
    kit?.paintFront(canvas, s, kitColor, color);
  }

  @override
  bool shouldRepaint(_FigurePainter o) => true;
}

/// Gym equipment drawn around the figure: benches, seats, cables, bars and
/// weights. Fixed parts (a pull-up bar, a pulley) are placed once from all the
/// poses so they stay still while the figure moves.
class GymKit {
  GymKit._(this.parts, this.handX, this.handTop, this.handMidY, this.crank);
  final Set<String> parts;
  final double handX, handTop, handMidY;
  final Pt crank;

  static GymKit of(Exercise e, List<Skeleton> frames) {
    final hands = [for (final f in frames) f.hands[0]];
    final feet = [for (final f in frames) ...f.feet];
    double avg(Iterable<double> xs) => xs.reduce((a, b) => a + b) / xs.length;
    return GymKit._(
      e.prop!.split('+').toSet(),
      avg(hands.map((h) => h.$1)),
      hands.map((h) => h.$2).reduce(math.min),
      avg(hands.map((h) => h.$2)),
      (avg(feet.map((q) => q.$1)), avg(feet.map((q) => q.$2))),
    );
  }

  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  static Offset _o(Pt p) => Offset(p.$1, p.$2);

  /// Machines and benches, under the figure.
  void paintBehind(Canvas canvas, Skeleton s, Color c) {
    final frame = _stroke(c.withValues(alpha: 0.55), 2.5);
    final pad = _stroke(c.withValues(alpha: 0.75), 5);
    const g = figureGround + 1.5;
    if (parts.contains('bench')) {
      // A pad along the back, on the side away from the chest.
      final dx = s.neck.$1 - s.hip.$1, dy = s.neck.$2 - s.hip.$2;
      final len = math.sqrt(dx * dx + dy * dy);
      var px = dy / len, py = -dx / len;
      if (py - px < -py + px) (px, py) = (-px, -py);
      final a = Offset(s.hip.$1 + px * 5 - dx / len * 6, s.hip.$2 + py * 5 - dy / len * 6);
      final b = Offset(s.neck.$1 + px * 5 + dx / len * 4, s.neck.$2 + py * 5 + dy / len * 4);
      canvas.drawLine(a, b, pad);
      final low = a.dy > b.dy ? a : b;
      canvas.drawLine(low, Offset(low.dx, g), frame);
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      if ((mid - low).distance > 4) canvas.drawLine(mid, Offset(mid.dx, g), frame);
    }
    if (parts.contains('seat')) {
      final y = s.hip.$2 + 5;
      canvas.drawLine(Offset(s.hip.$1 - 9, y), Offset(s.hip.$1 + 9, y), pad);
      canvas.drawLine(Offset(s.hip.$1, y), Offset(s.hip.$1, g), frame);
      canvas.drawLine(Offset(s.hip.$1 - 10, g), Offset(s.hip.$1 + 10, g), frame);
    }
    if (parts.contains('cable-high')) {
      final top = Offset(handX + 4, 8);
      canvas.drawLine(Offset(top.dx - 14, 4), Offset(top.dx + 14, 4), frame);
      canvas.drawCircle(top, 3, frame);
      canvas.drawLine(top, _o(s.hands[0]), _stroke(c.withValues(alpha: 0.8), 1.2));
    }
    if (parts.contains('cable-front')) {
      final x = figureW - 5.0;
      canvas.drawLine(Offset(x, 10), Offset(x, g), frame);
      final pulley = Offset(x - 3, handMidY);
      canvas.drawCircle(pulley, 3, frame);
      canvas.drawLine(pulley, _o(s.hands[0]), _stroke(c.withValues(alpha: 0.8), 1.2));
    }
    if (parts.contains('bar')) {
      final y = handTop - 1;
      canvas.drawLine(Offset(handX - 22, y), Offset(handX + 22, y), _stroke(c.withValues(alpha: 0.8), 3));
      canvas.drawLine(Offset(handX + 22, y), Offset(handX + 22, 4), frame);
    }
    if (parts.contains('treadmill')) {
      canvas.drawLine(const Offset(18, g - 2), const Offset(104, g - 2), pad);
      canvas.drawLine(const Offset(104, g - 2), const Offset(98, 50), frame);
      canvas.drawLine(const Offset(98, 50), const Offset(86, 54), frame);
    }
    if (parts.contains('rower')) {
      canvas.drawLine(const Offset(6, g - 1), const Offset(figureW - 6, g - 1), frame);
      canvas.drawLine(Offset(s.hip.$1 - 7, s.hip.$2 + 4), Offset(s.hip.$1 + 7, s.hip.$2 + 4), pad);
      canvas.drawCircle(Offset(figureW - 14, g - 10), 9, frame);
    }
    if (parts.contains('bike')) {
      final seat = Offset(s.hip.$1, s.hip.$2 + 5);
      final crank = _o(this.crank);
      canvas.drawLine(Offset(seat.dx - 7, seat.dy), Offset(seat.dx + 7, seat.dy), pad);
      canvas.drawLine(seat, crank, frame);
      canvas.drawLine(crank, Offset(handX, s.hands[0].$2 + 2), frame);
      canvas.drawLine(crank, Offset(crank.dx, g), frame);
      canvas.drawLine(Offset(crank.dx - 26, g), Offset(crank.dx + 22, g), frame);
      canvas.drawCircle(crank, 6, _stroke(c.withValues(alpha: 0.4), 1.5));
    }
  }

  /// Weights and pads that sit over the hands, feet or body.
  void paintFront(Canvas canvas, Skeleton s, Color c, Color accent) {
    final iron = Paint()..color = c.withValues(alpha: 0.9);
    final dim = Paint()..color = c.withValues(alpha: 0.4);
    void plate(Offset at) {
      canvas.drawCircle(at, 8, iron);
      canvas.drawCircle(at, 2, Paint()..color = accent);
    }

    void dumbbell(Pt h, Paint p) => canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: _o(h), width: 12, height: 5), const Radius.circular(2)), p);
    if (parts.contains('barbell')) plate(_o(s.hands[0]));
    if (parts.contains('barbell-back')) plate(Offset(s.neck.$1 - 3, s.neck.$2 + 2));
    if (parts.contains('barbell-hip')) plate(Offset(s.hip.$1, s.hip.$2 - 8));
    if (parts.contains('dumbbells')) {
      dumbbell(s.hands[1], dim);
      dumbbell(s.hands[0], iron);
    }
    if (parts.contains('kettlebell')) {
      final h = _o(s.hands[0]);
      canvas.drawCircle(h.translate(0, 5), 5.5, iron);
      canvas.drawCircle(h.translate(0, 1), 2.5, _stroke(c.withValues(alpha: 0.9), 1.5));
    }
    if (parts.contains('pad')) canvas.drawCircle(_o(s.feet[0]), 4, iron);
    if (parts.contains('platform')) {
      final k = s.knees[0], f = s.feet[0];
      final dx = f.$1 - k.$1, dy = f.$2 - k.$2;
      final len = math.sqrt(dx * dx + dy * dy);
      final n = Offset(-dy / len * 10, dx / len * 10);
      final at = Offset(f.$1 + dx / len * 3, f.$2 + dy / len * 3);
      canvas.drawLine(at - n, at + n, _stroke(c.withValues(alpha: 0.9), 4));
    }
  }
}
