import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../insights/insights_screen.dart';
import '../pro/pro_gate.dart';
import '../review/review_screen.dart';
import 'coach_adjust_card.dart';
import 'coach_calc.dart';
import 'coach_plan_card.dart';

/// Your life score for the week across six areas, how it's moving, and what
/// to work on next. Worked out on the phone from what you log.
class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key});

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> with Loader {
  List<WeekScore> _weeks = []; // oldest first, last = this week
  Goals _goals = const Goals();

  @override
  Future<void> fetch() async {
    final t = todayIso();
    final from = addDays(t, -34);
    final api = Api.instance;
    final r = await Future.wait([
      api.entries(from, t),
      api.goals(),
      api.habits(),
      api.habitLogs(from, t),
      api.timeEntries(DateTime(parseIso(from).year, parseIso(from).month, parseIso(from).day)),
      api.transactions(from, t),
      api.budgets(),
    ]);
    _goals = r[1] as Goals;
    final entries = {for (final e in r[0] as List<DailyEntry>) e.date: e};
    final done = {for (final l in r[3] as List<HabitLog>) if (l.status == 'done') '${l.habitId}|${l.date}'};
    final deep = <String, int>{};
    for (final te in r[4] as List<TimeEntry>) {
      if (!te.deep) continue;
      final d = isoDate(DateTime.utc(te.startedAt.year, te.startedAt.month, te.startedAt.day));
      deep[d] = (deep[d] ?? 0) + te.minutes;
    }
    final spend = <String, num>{};
    for (final x in r[5] as List<Txn>) {
      if (x.type == 'expense') spend[x.date] = (spend[x.date] ?? 0) + x.amount;
    }
    final budget = (r[6] as List<Budget>).where((b) => b.category == null).firstOrNull?.limit;
    _weeks = [
      for (var i = 4; i >= 0; i--)
        weekScore(
          start: addDays(t, -6 - 7 * i),
          end: addDays(t, -7 * i),
          entries: entries,
          goals: _goals,
          habits: r[2] as List<Habit>,
          doneLogs: done,
          deepByDay: deep,
          spendByDay: spend,
          monthlyBudget: budget,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AreaPage(
      title: 'Coach',
      body: ProGate(
        feature: 'coach',
        detail: 'A weekly plan and insights from everything you log, and one life score for your week across mind, sleep, body, habits, focus and money.',
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(onRefresh: reload, child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 60), children: _body(p))),
      ),
    );
  }

  List<Widget> _body(Palette p) {
    final now = _weeks.last, before = _weeks[_weeks.length - 2];
    final score = now.score;
    if (score == null) {
      return [const EmptyState(emoji: '🧭', title: 'Your life score starts with a few days of logging', hint: 'Check in, tick habits and log sleep or steps for a few days. Your score covers every area you track.')];
    }
    final diff = before.score == null ? null : score - before.score!;
    final tracked = now.pillars.entries.where((e) => e.value != null).toList()..sort((a, b) => a.value!.compareTo(b.value!));
    final weakest = tracked.take(2).where((e) => e.value! < 0.8).toList();
    final strongest = tracked.isEmpty ? null : tracked.last;

    return [
      GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          Text('Life score · last 7 days', style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 12),
          SizedBox(
            width: 150,
            height: 150,
            child: CustomPaint(
              painter: _Ring(score / 100, p.surface2, [p.accent, p.accent2, const Color(0xFF20C997)]),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$score', style: TextStyle(fontSize: 46, fontWeight: FontWeight.w800, color: p.text, letterSpacing: -1.5, height: 1)),
                  if (diff != null)
                    Text(diff == 0 ? 'Same as last week' : '${diff > 0 ? '↑' : '↓'} ${diff.abs()} vs last week', style: TextStyle(color: diff >= 0 ? p.good : p.bad, fontSize: 12, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final w in _weeks)
              Expanded(
                child: Column(children: [
                  Text(w.score?.toString() ?? '–', style: TextStyle(fontSize: 11, color: w == now ? p.accent : p.muted, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Container(
                    height: 6 + 44 * ((w.score ?? 0) / 100),
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: w == now ? LinearGradient(colors: [p.accent2, p.accent], begin: Alignment.topCenter, end: Alignment.bottomCenter) : null,
                      color: w == now ? null : p.accent.withValues(alpha: 0.22),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(w == now ? 'This week' : '${(_weeks.length - 1 - _weeks.indexOf(w))}w ago', style: TextStyle(fontSize: 10, color: p.muted)),
                ]),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('Areas'),
          for (final (id, emoji, label) in pillars)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(width: 28, child: Text(emoji, style: const TextStyle(fontSize: 18))),
                SizedBox(width: 64, child: Text(label, style: TextStyle(color: p.text, fontWeight: FontWeight.w500))),
                Expanded(child: now.pillars[id] == null ? Text('Not tracked', style: TextStyle(color: p.muted, fontSize: 12)) : Bar(now.pillars[id]!, height: 8, color: _tone(p, now.pillars[id]!))),
                SizedBox(
                  width: 40,
                  child: Text(now.pillars[id] == null ? '' : '${(now.pillars[id]! * 100).round()}', textAlign: TextAlign.right, style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      CoachAdjustCard(onChanged: reload),
      const CoachPlanCard(),
      const SizedBox(height: 12),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('For next week'),
          if (strongest != null)
            _tip(p, '💪', 'Keep it up: ${_label(strongest.key)}', 'Your best area at ${(strongest.value! * 100).round()}. Whatever you did this week, do it again.'),
          for (final w in weakest) _tip(p, '🎯', 'Lift ${_label(w.key).toLowerCase()}', suggestion(w.key, _goals)),
          if (weakest.isEmpty) _tip(p, '🌱', 'Everything is above 80', 'Pick one area and raise its goal a little in Settings.'),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReviewScreen())), icon: const Icon(Icons.event_note_outlined), label: const Text('Weekly review'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen())), icon: const Icon(Icons.lightbulb_outline), label: const Text('Patterns'))),
      ]),
      const SizedBox(height: 12),
      Text('Each area is scored against your own goals. Areas you don\'t track are left out, so they never pull the score down.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
    ];
  }

  String _label(String id) => pillars.firstWhere((x) => x.$1 == id).$3;
  Color _tone(Palette p, double v) => v >= 0.75 ? p.good : v >= 0.5 ? p.accent : p.warn;

  Widget _tip(Palette p, String emoji, String title, String body) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              Text(body, style: TextStyle(color: p.muted, fontSize: 13)),
            ]),
          ),
        ]),
      );
}

class _Ring extends CustomPainter {
  _Ring(this.value, this.track, this.colors);
  final double value;
  final Color track;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke);
    canvas.drawArc(
      r,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0.0, 1.0),
      false,
      Paint()
        ..shader = SweepGradient(colors: colors, startAngle: 0, endAngle: math.pi * 2, transform: const GradientRotation(-math.pi / 2)).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.value != value || old.track != track;
}
