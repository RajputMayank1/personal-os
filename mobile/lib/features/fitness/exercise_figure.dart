import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'figure.dart';

/// An animated stick figure doing the exercise, easing between its key poses.
class ExerciseFigure extends StatefulWidget {
  const ExerciseFigure({super.key, required this.exercise, this.width = 96, this.height = 80});
  final Exercise exercise;
  final double width, height;

  @override
  State<ExerciseFigure> createState() => _ExerciseFigureState();
}

class _ExerciseFigureState extends State<ExerciseFigure> with SingleTickerProviderStateMixin {
  late final List<Skeleton> _frames = layoutPoses(widget.exercise.poses);
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: (widget.exercise.loop * 1000).round()));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations || _frames.length < 2;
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
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.accent.withValues(alpha: 0.08), p.surface2.withValues(alpha: 0.5)]),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          painter: _FigurePainter(_at(_c.value), p.accent, p.border, widget.exercise.prop == 'wall' ? wallX : null),
        ),
      ),
    );
  }
}

class _FigurePainter extends CustomPainter {
  _FigurePainter(this.s, this.color, this.line, this.wallX);
  final Skeleton s;
  final Color color, line;
  final double? wallX;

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
  }

  @override
  bool shouldRepaint(_FigurePainter o) => true;
}
