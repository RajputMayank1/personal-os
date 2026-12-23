import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'rhythm_calc.dart';

/// Everything you did in the last four weeks, as rhythm events.
Future<Rhythm> loadRhythm() async {
  final api = Api.instance;
  final today = todayIso();
  final from = addDays(today, -27), to = addDays(today, 1);
  final r = await Future.wait([api.habitLogs(from, to), api.entries(from, today), api.timeEntries(parseIso(from)), api.transactions(from, to)]);
  final events = <RhythmEvent>[
    for (final l in r[0] as List)
      if (l.status == 'done') RhythmEvent(RhythmKind.habit, l.date as String, (l.at as DateTime?)?.toLocal()),
    for (final e in r[1] as List)
      if (e.hasCheckin as bool) RhythmEvent(RhythmKind.checkin, e.date as String),
    for (final t in r[2] as List) RhythmEvent(RhythmKind.focus, isoDate((t.startedAt as DateTime).toLocal()), (t.startedAt as DateTime).toLocal()),
    for (final t in r[3] as List)
      if (t.type != 'transfer') RhythmEvent(RhythmKind.money, t.date as String),
  ];
  return Rhythm.from(events, today);
}

String _delta(int? pct) => pct == null ? 'new' : '${pct >= 0 ? '+' : '−'}${pct.abs()}%';

/// "Your rhythm": stat tiles, this week against last, what the week was made
/// of, and the hours of the week you tend to get things done.
class RhythmScreen extends StatefulWidget {
  const RhythmScreen({super.key});

  @override
  State<RhythmScreen> createState() => _RhythmScreenState();
}

class _RhythmScreenState extends State<RhythmScreen> {
  Rhythm? _r;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await loadRhythm();
      if (mounted) setState(() => _r = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = _r;
    return AreaPage(
      title: 'Your rhythm',
      body: r == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: LoadError(
                        error: _error,
                        onRetry: () {
                          setState(() => _error = null);
                          _load();
                        },
                      ),
                    ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: [
                  Text('INSIGHTS', style: AppType.kicker(p.muted)),
                  const SizedBox(height: 4),
                  Text(
                    'How your week moves',
                    style: TextStyle(color: p.text, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.8),
                  ),
                  const SizedBox(height: 4),
                  Text('Habits ticked, check-ins, focus sessions and money logged, over the last 7 days.', style: TextStyle(color: p.muted)),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, c) {
                      final cols = c.maxWidth >= 640 ? 4 : 2;
                      final w = (c.maxWidth - 10 * (cols - 1)) / cols;
                      final tiles = [
                        BentoMiniCard(value: '${r.total}', label: 'Things done this week', inverse: true, size: 34),
                        BentoMiniCard(value: _delta(r.deltaPct), label: 'Against last week', size: 34, color: (r.deltaPct ?? 0) >= 0 ? p.good : p.bad),
                        BentoMiniCard(value: r.dailyAverage.toStringAsFixed(r.dailyAverage < 10 ? 1 : 0), label: 'A day on average', size: 34),
                        BentoMiniCard(value: r.bestDay ?? '—', label: 'Most active day', size: 34),
                      ];
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [for (final t in tiles) SizedBox(width: w, child: t)],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  GlassCard(
                    radius: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const CardTitle('Day by day'),
                        _Legend(),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 180,
                          child: WeekCompareChart(thisWeek: r.thisWeek, lastWeek: r.lastWeek, days: r.days),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  GlassCard(
                    radius: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const CardTitle('What it was made of'),
                        for (final k in RhythmKind.values) _KindRow(kind: k, now: r.byKind[k]!, before: r.lastByKind[k]!, max: math.max(1, r.byKind.values.reduce(math.max))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  GlassCard(
                    radius: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const CardTitle('Hours of the week'),
                        Text(
                          r.peak == null ? 'Tick habits and run focus sessions to see when you get things done.' : 'You get the most done on ${r.peak}. Darker means busier, over the last four weeks.',
                          style: TextStyle(color: p.muted, fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        HourGrid(hours: r.hours),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Legend extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget item(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 3,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 6),
        Text(t, style: TextStyle(color: p.muted, fontSize: 12)),
      ],
    );
    return Wrap(spacing: 16, children: [item(p.accent, 'Last 7 days'), item(p.faint, 'The week before')]);
  }
}

class _KindRow extends StatelessWidget {
  const _KindRow({required this.kind, required this.now, required this.before, required this.max});
  final RhythmKind kind;
  final int now, before, max;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = now - before;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(rhythmKindLabel[kind]!, style: TextStyle(color: p.text, fontSize: 13.5)),
              ),
              Text(
                '$now',
                style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                child: Text(
                  d == 0 ? '=' : '${d > 0 ? '+' : '−'}${d.abs()}',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: d > 0
                        ? p.good
                        : d < 0
                        ? p.bad
                        : p.faint,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: now / max, minHeight: 4, backgroundColor: p.text.withValues(alpha: 0.08), color: p.accent),
          ),
        ],
      ),
    );
  }
}

/// Two smooth lines: the last seven days (solid) over the week before (quiet).
class WeekCompareChart extends StatelessWidget {
  const WeekCompareChart({super.key, required this.thisWeek, required this.lastWeek, required this.days, this.labels = true});
  final List<int> thisWeek, lastWeek;
  final List<String> days;
  final bool labels;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      label: 'Last 7 days: ${thisWeek.join(', ')}. The week before: ${lastWeek.join(', ')}.',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) =>
            CustomPaint(size: Size.infinite, painter: _ComparePainter(thisWeek, lastWeek, [for (final d in days) weekdayShort[weekdayBit(d)]], t, p.accent, p.faint, p.text, p.surface, labels)),
      ),
    );
  }
}

class _ComparePainter extends CustomPainter {
  _ComparePainter(this.a, this.b, this.names, this.t, this.ink, this.quiet, this.text, this.dot, this.labels);
  final List<int> a, b;
  final List<String> names;
  final double t;
  final Color ink, quiet, text, dot;
  final bool labels;

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = labels ? 20.0 : 4.0;
    final h = size.height - bottom - 8, w = size.width;
    final top = math.max(1, [...a, ...b].reduce(math.max)).toDouble();
    Offset pt(int i, int v) => Offset(8 + (w - 16) * i / 6, 8 + h - h * (v / top) * t);
    final grid = Paint()
      ..color = text.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    for (var g = 0; g <= 2; g++) {
      final y = 8 + h * g / 2;
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
    }
    Path smooth(List<int> v) {
      final path = Path()..moveTo(pt(0, v[0]).dx, pt(0, v[0]).dy);
      for (var i = 1; i < v.length; i++) {
        final p0 = pt(i - 1, v[i - 1]), p1 = pt(i, v[i]);
        final mx = (p0.dx + p1.dx) / 2;
        path.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
      }
      return path;
    }

    canvas.drawPath(
      smooth(b),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = quiet,
    );
    canvas.drawPath(
      smooth(a),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..color = ink,
    );
    for (var i = 0; i < 7; i++) {
      final c = pt(i, a[i]);
      canvas.drawCircle(c, i == 6 ? 5.5 : 4, Paint()..color = dot);
      canvas.drawCircle(
        c,
        i == 6 ? 5.5 : 4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ink,
      );
      if (labels) {
        final tp = TextPainter(
          text: TextSpan(
            text: names[i],
            style: TextStyle(color: text.withValues(alpha: 0.55), fontSize: 11),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(c.dx - tp.width / 2, size.height - tp.height));
      }
    }
  }

  @override
  bool shouldRepaint(_ComparePainter o) => o.t != t || o.a != a || o.b != b || o.ink != ink;
}

/// Seven rows (Mon–Sun) by 12 two-hour blocks; darker is busier.
class HourGrid extends StatelessWidget {
  const HourGrid({super.key, required this.hours});
  final List<List<int>> hours;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final blocks = [
      for (final row in hours) [for (var h = 0; h < 24; h += 2) row[h] + row[h + 1]],
    ];
    final top = math.max(1, blocks.expand((r) => r).reduce(math.max));
    const order = [1, 2, 3, 4, 5, 6, 0];
    return Column(
      children: [
        for (final d in order)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(weekdayShort[d], style: TextStyle(color: p.muted, fontSize: 11)),
                ),
                for (var b = 0; b < 12; b++)
                  Expanded(
                    child: Tooltip(
                      message: '${weekdayShort[d]} ${b * 2}:00–${b * 2 + 2}:00 · ${blocks[d][b]}',
                      child: Container(
                        height: 18,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          color: blocks[d][b] == 0 ? p.text.withValues(alpha: 0.06) : Color.lerp(p.accent.withValues(alpha: 0.18), p.accent, blocks[d][b] / top),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Row(
          children: [
            const SizedBox(width: 34),
            for (final l in ['12a', '', '4a', '', '8a', '', '12p', '', '4p', '', '8p', ''])
              Expanded(
                child: Text(l, style: TextStyle(color: p.faint, fontSize: 10)),
              ),
          ],
        ),
      ],
    );
  }
}

/// On Today: this week's count, the change, and a small two-line chart.
class RhythmCard extends StatefulWidget {
  const RhythmCard({super.key});

  @override
  State<RhythmCard> createState() => _RhythmCardState();
}

class _RhythmCardState extends State<RhythmCard> {
  Rhythm? _r;

  @override
  void initState() {
    super.initState();
    loadRhythm()
        .then((r) {
          if (mounted) setState(() => _r = r);
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = _r;
    if (r == null || r.total + r.lastTotal == 0) return const SizedBox.shrink();
    final up = (r.deltaPct ?? 0) >= 0;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        radius: 24,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RhythmScreen())),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('RHYTHM OF THE WEEK', style: AppType.kicker(p.muted))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: p.text.withValues(alpha: 0.15)),
                  ),
                  child: Text('7 DAYS', style: AppType.kicker(p.muted).copyWith(fontSize: 10)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${r.total}',
                  style: TextStyle(color: p.text, fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: -1.5, height: 1),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('things done\nhabits, check-ins, focus, money', style: TextStyle(color: p.muted, fontSize: 12)),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(up ? Icons.trending_up_rounded : Icons.trending_down_rounded, size: 16, color: up ? p.good : p.bad),
                        const SizedBox(width: 4),
                        Text(
                          _delta(r.deltaPct),
                          style: TextStyle(color: p.text, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    Text('on the week before', style: TextStyle(color: p.muted, fontSize: 11)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 110,
              child: WeekCompareChart(thisWeek: r.thisWeek, lastWeek: r.lastWeek, days: r.days),
            ),
          ],
        ),
      ),
    );
  }
}
