import 'package:flutter/material.dart';

import 'theme.dart';

/// Rounded bars, one per day, that turn green on days that hit the goal, with
/// a dashed goal line, like the web app's charts. Tap a bar for its value.
class BarChart extends StatefulWidget {
  const BarChart({super.key, required this.values, this.goal, this.labels, this.format, this.height = 140, this.lowerIsBetter = false, this.color});
  final List<num?> values;
  final num? goal;
  final List<String>? labels;
  final String Function(num)? format;
  final double height;
  final bool lowerIsBetter;
  final Color? color;

  @override
  State<BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<BarChart> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final vals = widget.values;
    final fmt = widget.format ?? (n) => n.toStringAsFixed(n == n.roundToDouble() ? 0 : 1);
    final present = vals.whereType<num>().toList();
    final avg = present.isEmpty ? null : present.reduce((a, b) => a + b) / present.length;
    final hits = widget.goal == null ? null : present.where((v) => widget.lowerIsBetter ? v <= widget.goal! : v >= widget.goal!).length;
    final picked = _picked == null ? null : vals[_picked!];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(
          picked != null ? '${widget.labels?[_picked!] ?? ''}  ${fmt(picked)}' : avg == null ? 'No data yet' : 'Avg ${fmt(avg)}',
          style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 13),
        ),
        const Spacer(),
        if (hits != null && present.isNotEmpty) Text('Goal hit $hits/${present.length}', style: TextStyle(color: p.muted, fontSize: 12)),
      ]),
      const SizedBox(height: 8),
      SizedBox(
        height: widget.height,
        child: LayoutBuilder(
          builder: (context, c) => GestureDetector(
            onTapDown: (d) {
              final i = (d.localPosition.dx / c.maxWidth * vals.length).floor().clamp(0, vals.length - 1);
              setState(() => _picked = _picked == i ? null : i);
            },
            child: CustomPaint(
              size: Size(c.maxWidth, widget.height),
              painter: _BarsPainter(vals, widget.goal, widget.lowerIsBetter, widget.color ?? p.accent, p.good, p.surface2, p.muted, _picked),
            ),
          ),
        ),
      ),
      if (widget.labels != null && vals.length <= 7)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [for (final l in widget.labels!) Expanded(child: Text(l, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: p.muted)))]),
        ),
    ]);
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.values, this.goal, this.lowerIsBetter, this.color, this.good, this.track, this.muted, this.picked);
  final List<num?> values;
  final num? goal;
  final bool lowerIsBetter;
  final Color color, good, track, muted;
  final int? picked;

  @override
  void paint(Canvas canvas, Size size) {
    final present = values.whereType<num>();
    final max = [...present, goal ?? 0].fold<num>(0, (a, b) => b > a ? b : a) * 1.1;
    if (max <= 0) return;
    final n = values.length;
    final slot = size.width / n;
    final w = (slot * 0.62).clamp(2.0, 28.0);
    for (var i = 0; i < n; i++) {
      final x = slot * i + (slot - w) / 2;
      final r = Radius.circular(w / 2.5);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, w, size.height), r), Paint()..color = track.withValues(alpha: 0.5));
      final v = values[i];
      if (v == null) continue;
      final h = (v / max * size.height).clamp(2.0, size.height);
      final hit = goal != null && (lowerIsBetter ? v <= goal! : v >= goal!);
      final c = hit ? good : color;
      final rect = Rect.fromLTWH(x, size.height - h, w, h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, r),
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c, c.withValues(alpha: picked == null || picked == i ? 0.55 : 0.25)]).createShader(rect)
          ..color = c.withValues(alpha: picked == null || picked == i ? 1 : 0.4),
      );
    }
    if (goal != null) {
      final y = size.height - goal! / max * size.height;
      final paint = Paint()
        ..color = muted.withValues(alpha: 0.7)
        ..strokeWidth = 1;
      for (double x = 0; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, y), Offset((x + 4).clamp(0, size.width), y), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) => old.values != values || old.picked != picked || old.color != color;
}
