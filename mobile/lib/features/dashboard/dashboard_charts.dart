import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Runs 0 to 1 once when the dashboard opens; charts, the ring and the big
/// numbers all follow it. At rest straight away when motion is turned off.
class Entrance extends InheritedNotifier<Animation<double>> {
  const Entrance({super.key, required Animation<double> animation, required super.child}) : super(notifier: animation);

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Entrance>()?.notifier?.value ?? 1;
}

/// Plain columns, today's in the accent colour. A day with nothing logged is
/// a faint dash on the baseline, and a goal is a dashed line across.
class MiniBars extends StatelessWidget {
  const MiniBars(this.values, {super.key, this.goal, this.labels});
  final List<num?> values;
  final num? goal;
  final List<String>? labels;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return CustomPaint(size: Size.infinite, painter: _BarsPainter(Entrance.of(context), values, goal, labels, p.accent, p.accent2, p.text, MediaQuery.textScalerOf(context)));
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.t, this.values, this.goal, this.labels, this.ink, this.today, this.text, this.scaler);
  final double t;
  final List<num?> values;
  final num? goal;
  final List<String>? labels;
  final Color ink, today, text;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0 || size.height < 8) return;
    var bottom = size.height;
    final step = size.width / n;
    // Day letters only when there's room for them under the columns.
    if (labels != null && size.height >= 44) {
      for (var i = 0; i < n; i++) {
        final tp = TextPainter(
          text: TextSpan(text: labels![i], style: TextStyle(color: text.withValues(alpha: i == n - 1 ? 0.9 : 0.5), fontSize: 9.5, fontWeight: FontWeight.w600)),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout();
        tp.paint(canvas, Offset(step * i + (step - tp.width) / 2, size.height - tp.height));
        bottom = math.min(bottom, size.height - tp.height - 4);
      }
    }
    final top = [goal ?? 0, ...values.map((v) => v ?? 0)].fold<num>(0, math.max);
    final w = math.min(step * 0.62, 30.0);
    for (var i = 0; i < n; i++) {
      final v = values[i] ?? 0;
      final h = top <= 0 || v <= 0 ? 0.0 : math.max(3.0, bottom * v / top * Curves.easeOutCubic.transform(((t * 1.6 - i * 0.6 / n)).clamp(0.0, 1.0)));
      final x = step * i + (step - w) / 2;
      final rect = h == 0 ? Rect.fromLTWH(x, bottom - 2.5, w, 2.5) : Rect.fromLTWH(x, bottom - h, w, h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(math.min(5, rect.height / 2))),
        Paint()..color = h == 0 ? text.withValues(alpha: 0.18) : (i == n - 1 ? today : ink.withValues(alpha: 0.82)),
      );
    }
    if (goal != null && goal! > 0 && top > 0) _dashed(canvas, bottom - bottom * goal! / top, size.width, text.withValues(alpha: 0.45));
  }

  @override
  bool shouldRepaint(_BarsPainter o) => o.t != t || o.values != values || o.goal != goal || o.ink != ink || o.scaler != scaler;
}

void _dashed(Canvas canvas, double y, double width, Color color) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = 1;
  final yy = math.max(0.5, y);
  for (var x = 0.0; x < width; x += 7) {
    canvas.drawLine(Offset(x, yy), Offset(math.min(x + 4, width), yy), paint);
  }
}

/// One line with a dot on the latest point. Gaps are bridged. [target] is a
/// dashed level; [guide] is a dashed slope from zero to that value at the end
/// of [span] points (an even spending pace).
class MiniLine extends StatelessWidget {
  const MiniLine(this.values, {super.key, this.target, this.guide, this.span, this.fromZero = false, this.low, this.high});
  final List<num?> values;
  final num? target;
  final num? guide;
  final int? span;
  final bool fromZero;

  /// A fixed scale, so a 1 to 5 rating never looks like a crash.
  final num? low, high;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return CustomPaint(size: Size.infinite, painter: _LinePainter(Entrance.of(context), this, p.accent, p.accent2, p.text));
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.t, this.c, this.ink, this.dot, this.text);
  final double t;
  final MiniLine c;
  final Color ink, dot, text;

  @override
  void paint(Canvas canvas, Size size) {
    final seen = [for (final v in c.values) ?v];
    if (seen.isEmpty || size.height < 8) return;
    final n = math.max(c.span ?? c.values.length, 2);
    final all = [...seen, ?c.target, ?c.guide, if (c.fromZero) 0];
    var lo = all.reduce(math.min).toDouble(), hi = all.reduce(math.max).toDouble();
    if (c.low != null) lo = c.low!.toDouble();
    if (c.high != null) hi = c.high!.toDouble();
    if (hi - lo < 0.5) {
      lo -= 0.5;
      hi += 0.5;
    }
    const pad = 5.0;
    double x(int i) => pad + (size.width - pad * 2) * i / (n - 1);
    double y(num v) => pad + (size.height - pad * 2) * (1 - (v - lo) / (hi - lo));
    final quiet = text.withValues(alpha: 0.45);
    if (c.target != null) _dashed(canvas, y(c.target!), size.width, quiet);
    if (c.guide != null) {
      final a = Offset(x(0), y(0)), b = Offset(x(n - 1), y(c.guide!));
      final len = (b - a).distance;
      for (var d = 0.0; d < len; d += 7) {
        canvas.drawLine(Offset.lerp(a, b, d / len)!, Offset.lerp(a, b, math.min(1, (d + 4) / len))!, Paint()
          ..color = quiet
          ..strokeWidth = 1);
      }
    }
    final pts = [for (final (i, v) in c.values.indexed) if (v != null) Offset(x(i), y(v))];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final mx = (pts[i - 1].dx + pts[i].dx) / 2;
      path.cubicTo(mx, pts[i - 1].dy, mx, pts[i].dy, pts[i].dx, pts[i].dy);
    }
    // The line draws itself from left to right.
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, size.width * t, size.height));
    if (pts.length > 1) {
      final area = Path.from(path)
        ..lineTo(pts.last.dx, size.height)
        ..lineTo(pts.first.dx, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [ink.withValues(alpha: 0.16), ink.withValues(alpha: 0)]).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..color = ink,
      );
    }
    canvas.restore();
    if (t >= pts.last.dx / size.width) canvas.drawCircle(pts.last, 4, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.t != t || o.c != c || o.ink != ink;
}
