import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dates.dart';
import 'theme.dart';

/// A calendar heatmap: one column per week (Monday at the top), the last
/// [weeks] weeks up to [end]. [values] maps dates to 0..1.
class Heatmap extends StatelessWidget {
  const Heatmap({super.key, required this.values, required this.end, this.weeks = 26, this.color, this.onTap});
  final Map<String, double> values;
  final String end;
  final int weeks;
  final Color? color;
  final void Function(String date)? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = color ?? p.good;
    final endMonday = addDays(end, -((weekdayBit(end) + 6) % 7));
    final start = addDays(endMonday, -(weeks - 1) * 7);
    return LayoutBuilder(builder: (context, box) {
      const gap = 3.0;
      final cell = math.min(14.0, (box.maxWidth - gap * (weeks - 1)) / weeks);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: cell * 7 + gap * 6,
          child: Row(children: [
            for (var w = 0; w < weeks; w++) ...[
              if (w > 0) const SizedBox(width: gap),
              Column(children: [
                for (var d = 0; d < 7; d++) ...[
                  if (d > 0) const SizedBox(height: gap),
                  () {
                    final date = addDays(start, w * 7 + d);
                    final future = date.compareTo(end) > 0;
                    final v = values[date] ?? 0;
                    return GestureDetector(
                      onTap: future || onTap == null ? null : () => onTap!(date),
                      child: Tooltip(
                        message: future ? '' : '${longDate(date)}${v > 0 ? '' : ' · nothing'}',
                        child: Container(
                          width: cell,
                          height: cell,
                          decoration: BoxDecoration(
                            color: future ? Colors.transparent : (v <= 0 ? p.surface2 : Color.lerp(c.withValues(alpha: 0.25), c, v.clamp(0, 1))),
                            borderRadius: BorderRadius.circular(cell * 0.28),
                          ),
                        ),
                      ),
                    );
                  }(),
                ],
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Text(monthLabel(start), style: TextStyle(color: p.muted, fontSize: 10)),
          const Spacer(),
          Text('Less', style: TextStyle(color: p.muted, fontSize: 10)),
          const SizedBox(width: 4),
          for (final v in [0.0, 0.33, 0.66, 1.0])
            Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(left: 2),
              decoration: BoxDecoration(color: v == 0 ? p.surface2 : Color.lerp(c.withValues(alpha: 0.25), c, v), borderRadius: BorderRadius.circular(2)),
            ),
          const SizedBox(width: 4),
          Text('More', style: TextStyle(color: p.muted, fontSize: 10)),
        ]),
      ]);
    });
  }
}

/// A progress ring with a two-colour gradient and anything in the middle.
class Ring extends StatelessWidget {
  const Ring({super.key, required this.value, required this.colors, this.size = 96, this.stroke = 9, this.child});
  final double value;
  final List<Color> colors;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(value.isNaN ? 0 : value.clamp(0, 1).toDouble(), colors, stroke, context.pal.surface2),
          child: Center(child: child),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.colors, this.stroke, this.track);
  final double value;
  final List<Color> colors;
  final double stroke;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke);
    if (value <= 0) return;
    final paint = Paint()
      ..shader = SweepGradient(colors: [colors.first, colors.last, colors.first], transform: const GradientRotation(-math.pi / 2)).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.colors != colors || old.track != track;
}

/// Seven day columns with an optional goal line.
class WeekColumns extends StatelessWidget {
  const WeekColumns({super.key, required this.days, this.goal = 0, required this.colors, this.unit = 'm'});
  final List<(String, num)> days;
  final num goal;
  final List<Color> colors;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final top = [goal, ...days.map((d) => d.$2)].fold<num>(1, (a, b) => math.max(a, b));
    return SizedBox(
      height: 94 + MediaQuery.textScalerOf(context).scale(38),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (date, v) in days)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text(v <= 0 ? '' : unit == 'm' && v >= 60 ? '${v ~/ 60}h${v.round() % 60 == 0 ? '' : ' ${v.round() % 60}'}' : '${v.round()}${unit == 'm' ? 'm' : ''}', maxLines: 1, style: TextStyle(color: p.muted, fontSize: 10)),
              const SizedBox(height: 2),
              Container(
                height: math.max(4, 90 * v / top).toDouble(),
                margin: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: v > 0 ? LinearGradient(colors: colors, begin: Alignment.bottomCenter, end: Alignment.topCenter) : null,
                  color: v > 0 ? null : p.surface2,
                  border: goal > 0 && v >= goal ? Border.all(color: p.good, width: 1.5) : null,
                ),
              ),
              const SizedBox(height: 4),
              Text(weekdayShort[weekdayBit(date)].substring(0, 1), style: TextStyle(color: p.muted, fontSize: 11)),
            ]),
          ),
      ]),
    );
  }
}

Color hex(String h) => Color(int.parse('FF${h.replaceAll('#', '')}', radix: 16));
