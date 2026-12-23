import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import 'futures_calc.dart';

/// Night colours for the fork, the same in light and dark mode: it's a window
/// onto somewhere else, so it doesn't follow the page.
class ForkColors {
  ForkColors._();
  static const top = Color(0xFF17181A);
  static const bottom = Color(0xFF2B231C);
  static const now = Color(0xFFB4B6B0);
  static const next = Color(0xFFF3A860);
  static const worse = Color(0xFFE98B80);
  static const text = Color(0xFFF4F3EE);
  static const muted = Color(0xFFA7A8A2);
}

/// One thing drawn on the fork.
class ForkStrand {
  const ForkStrand({required this.gain, required this.sd, required this.strength, this.past = const [], this.since = const [], this.marks = const []});

  /// How much better a day is than now (the slope of the changed road).
  final double gain;

  /// The usual swing of a single day, for the soft edge around each road.
  final double sd;

  /// How big a change this is for you, 0 to 1. Sets how far the roads part.
  final double strength;

  /// Running difference from your average, one value a day, ending at the fork.
  final List<double> past;

  /// The same from the fork to yesterday, once you've chosen.
  final List<double> since;

  /// Days from the fork with something worth a star.
  final List<int> marks;
}

/// The running difference from your average over the days before the fork:
/// where it wanders is your real ups and downs.
List<double> runningGap(Lever l, String origin, {int window = futuresWindow}) {
  final out = <double>[];
  var sum = 0.0;
  final avg = l.perDay(l.now);
  for (var i = window; i >= 1; i--) {
    final v = l.daily[addDays(origin, -i)];
    if (v != null) sum += (v - avg) * l.info.better;
    out.add(sum);
  }
  return out;
}

/// The same measure from the fork on, against the average you started from.
List<double> sinceGap(Lever l, double from, Map<String, num> since, String origin, String today) {
  final out = <double>[];
  var sum = 0.0;
  for (var d = origin; d.compareTo(today) < 0; d = addDays(d, 1)) {
    final v = since[d];
    if (v != null) sum += (v - l.perDay(from)) * l.info.better;
    out.add(sum);
  }
  return out;
}

/// The road so far, then two: straight on, or the one you're considering.
/// Everything is measured against today's pace, so the lower road is flat.
class ForkPainter extends CustomPainter {
  ForkPainter({required this.main, required this.others, required this.days, required this.draw, this.at, this.endLabel = '', this.showLabels = true, this.scale = 1});
  final ForkStrand main;
  final List<ForkStrand> others;

  /// Days from the fork to the right-hand edge.
  final int days;

  /// 0 to 1 while the roads are being drawn.
  final double draw;

  /// A day from the fork that's being looked at.
  final double? at;
  final String endLabel;
  final bool showLabels;

  /// Line and text size, for the 1080-wide share image.
  final double scale;

  static const pastShare = 0.25;

  /// The day under a touch, or null left of the fork.
  static double dayAt(double x, double width, int days) => ((x / width - pastShare) / (1 - pastShare - 0.045)).clamp(0.0, 1.0) * days;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final labelH = showLabels ? 26.0 * scale : 0.0;
    final forkX = w * pastShare, endX = w * (1 - 0.045);
    final worse = main.gain < 0;
    // A better road climbs from low on the picture; a worse one falls from high.
    final baseY = (h - labelH) * (worse ? 0.34 : 0.70);
    final room = worse ? (h - labelH) * 0.94 - baseY : baseY - h * 0.14;
    double x(double day) => forkX + (endX - forkX) * day / days;

    // One scale for the whole picture: units up the page.
    final endGap = main.gain.abs() * days;
    final height = room * (0.45 + 0.55 * main.strength.clamp(0.0, 1.0));
    final swing = main.sd * math.sqrt(days);
    final wander = main.past.fold<double>(0, (m, v) => math.max(m, v.abs()));
    final per = endGap > 1e-9 ? height / endGap : (h * 0.16) / math.max(1e-9, math.max(swing, wander));
    // The weeks before have their own scale, or their ups and downs would be too small to see.
    final pastPer = h * 0.13 / math.max(1e-9, wander);

    // The day you're standing on.
    canvas.drawLine(
      Offset(forkX, h * 0.08),
      Offset(forkX, h - labelH),
      Paint()
        ..color = ForkColors.text.withValues(alpha: 0.14)
        ..strokeWidth = scale,
    );

    final reach = days * draw;
    Path band(double gain, double maxHalf) {
      final up = <Offset>[], down = <Offset>[];
      const n = 48;
      for (var i = 0; i <= n; i++) {
        final d = reach * i / n;
        final half = math.min(main.sd * math.sqrt(d) * per, maxHalf);
        final y = baseY - gain * d * per;
        up.add(Offset(x(d), y - half));
        down.add(Offset(x(d), y + half));
      }
      return Path()..addPolygon([...up, ...down.reversed], true);
    }

    final next = worse ? ForkColors.worse : ForkColors.next;
    final moved = main.gain.abs() > 1e-9;
    final soft = h * 0.10;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h - labelH));
    canvas.drawPath(band(0, soft), Paint()..color = ForkColors.now.withValues(alpha: 0.10));
    if (moved) canvas.drawPath(band(main.gain, soft), Paint()..color = next.withValues(alpha: 0.13));

    // The other changes, as quieter roads leaving the same point.
    for (final o in others) {
      final dir = o.gain >= 0 ? -1 : 1;
      final roomO = dir < 0 ? baseY - h * 0.12 : (h - labelH) * 0.94 - baseY;
      final yEnd = baseY + dir * roomO * (0.25 + 0.6 * o.strength.clamp(0.0, 1.0)) * draw;
      canvas.drawLine(
        Offset(forkX, baseY),
        Offset(x(reach), yEnd),
        Paint()
          ..color = (o.gain >= 0 ? ForkColors.next : ForkColors.worse).withValues(alpha: 0.26)
          ..strokeWidth = 1.4 * scale
          ..strokeCap = StrokeCap.round,
      );
    }

    // Eight weeks of real days leading here, one dot each.
    if (main.past.isNotEmpty) {
      final pts = [for (final (i, v) in main.past.indexed) Offset(w * 0.04 + (forkX - w * 0.04) * (i + 1) / main.past.length, baseY - (v - main.past.last) * pastPer)];
      final line = Path()..addPolygon(pts, false);
      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * scale
          ..strokeJoin = StrokeJoin.round
          ..color = ForkColors.text.withValues(alpha: 0.35),
      );
      for (final (i, o) in pts.indexed) {
        canvas.drawCircle(o, 1.5 * scale, Paint()..color = ForkColors.text.withValues(alpha: 0.35 + 0.6 * i / pts.length));
      }
    }

    void road(double gain, Color c, double width) {
      final from = Offset(forkX, baseY), to = Offset(x(reach), baseY - gain * reach * per);
      canvas.drawLine(
        from,
        to,
        Paint()
          ..color = c.withValues(alpha: 0.35)
          ..strokeWidth = width * 3.2
          ..strokeCap = StrokeCap.round
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 * scale),
      );
      canvas.drawLine(
        from,
        to,
        Paint()
          ..color = c
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }

    road(0, ForkColors.now, 2.2 * scale);
    if (moved) road(main.gain, next, 3.2 * scale);

    // Where you've really walked since choosing.
    if (main.since.isNotEmpty) {
      final pts = [Offset(forkX, baseY), for (final (i, v) in main.since.indexed) Offset(x(i + 1.0), baseY - v * per)];
      canvas.drawPath(
        Path()..addPolygon(pts, false),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6 * scale
          ..strokeJoin = StrokeJoin.round
          ..color = ForkColors.text,
      );
      canvas.drawCircle(pts.last, 5 * scale, Paint()..color = ForkColors.text);
    }
    canvas.restore();

    // Things that happen on the way.
    for (final m in main.marks) {
      if (!moved || m > reach) continue;
      final o = Offset(x(m.toDouble()), baseY - main.gain * m * per);
      canvas.drawCircle(o, 5 * scale, Paint()..color = ForkColors.top);
      canvas.drawCircle(
        o,
        5 * scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * scale
          ..color = next,
      );
    }

    canvas.drawCircle(Offset(forkX, baseY), 10 * scale, Paint()..color = ForkColors.text.withValues(alpha: 0.16));
    canvas.drawCircle(Offset(forkX, baseY), 5 * scale, Paint()..color = ForkColors.text);

    // Two walkers: at the end of each road, or on the day under your finger.
    final d = math.min(at ?? days.toDouble(), reach);
    if (at != null) {
      canvas.drawLine(
        Offset(x(d), h * 0.08),
        Offset(x(d), h - labelH),
        Paint()
          ..color = ForkColors.text.withValues(alpha: 0.35)
          ..strokeWidth = scale,
      );
    }
    void walker(double gain, Color c) {
      final o = Offset(x(d), baseY - gain * d * per);
      canvas.drawCircle(o, 11 * scale, Paint()..color = c.withValues(alpha: 0.22));
      canvas.drawCircle(o, 6 * scale, Paint()..color = c);
    }

    walker(0, ForkColors.now);
    if (moved) walker(main.gain, next);

    if (showLabels) {
      void label(String s, double at, TextAlign a, {double alpha = 0.6}) {
        final tp = TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(color: ForkColors.text.withValues(alpha: alpha), fontSize: 11 * scale, fontWeight: FontWeight.w500),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final dx = switch (a) { TextAlign.right => at - tp.width, TextAlign.center => at - tp.width / 2, _ => at };
        tp.paint(canvas, Offset(dx, h - tp.height - 2 * scale));
      }

      label('8 weeks', w * 0.04, TextAlign.left);
      label(main.since.isEmpty ? 'Today' : 'You chose', forkX, TextAlign.center, alpha: 0.95);
      label(endLabel, w * 0.97, TextAlign.right);
    }
  }

  @override
  bool shouldRepaint(ForkPainter o) => o.main != main || o.others != others || o.days != days || o.draw != draw || o.at != at || o.endLabel != endLabel;
}
