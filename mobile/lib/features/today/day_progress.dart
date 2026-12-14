import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../cairn/cairn_calc.dart';
import '../cairn/cairn_stack.dart';
import '../habits/habits_store.dart';

const _days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/// The top of Today: the weekday in big type, how much of today is done as a
/// percentage beside today's stack of stones, what it's made of, and the week
/// as a strip of days with a ring each.
class DayProgressHero extends StatelessWidget {
  const DayProgressHero({super.key, required this.habits, required this.tasks, required this.checkedIn, this.onCheckin, this.onHabits});
  final HabitsStore habits;
  final List<Task> tasks;
  final bool checkedIn;
  final VoidCallback? onCheckin;
  final VoidCallback? onHabits;

  /// Habits scheduled on a fixed day ("x times a week" ones count only when done, like the cairn).
  static int _due(HabitsStore s, String date) => s.habits.where((h) => h.perWeek == null && h.isDue(date, weekdayBit(date))).length;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: habits, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final p = context.pal;
    final today = habits.today;
    final week = cairnWeek(habits.habits, habits.logs, today);
    final now = week.last;
    final habitsDue = math.max(_due(habits, today), now.stones.length);
    final tasksDone = tasks.where((t) => t.done).length;
    final parts = <(String, int, int, Color)>[
      if (habitsDue > 0) ('Habits', now.stones.length, habitsDue, const Color(0xFF7BA88A)),
      if (tasks.isNotEmpty) ('Top tasks', tasksDone, tasks.length, p.accent2),
      ('Check-in', checkedIn ? 1 : 0, 1, const Color(0xFFE59AA0)),
    ];
    final done = parts.fold(0, (n, x) => n + x.$2), total = parts.fold(0, (n, x) => n + x.$3);
    final pct = total == 0 ? 0 : (done * 100 / total).round();
    final d = parseIso(today);
    final wide = MediaQuery.sizeOf(context).width >= 420;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GlassCard(
        radius: 28,
        padding: const EdgeInsets.fromLTRB(20, 18, 18, 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            flex: 5,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_days[d.weekday % 7], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text, fontSize: wide ? 34 : 28, fontWeight: FontWeight.w700, letterSpacing: -1)),
              const SizedBox(height: 2),
              Text('${monthNames[d.month - 1].substring(0, 3)} ${d.day} · ${pct >= 100 ? 'all done' : pct >= 50 ? 'going well' : 'just getting going'}', style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 14),
              for (final (label, a, b, c) in parts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: InkWell(
                    onTap: label == 'Check-in' ? onCheckin : label == 'Habits' ? onHabits : null,
                    child: Row(children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(label, style: TextStyle(color: p.muted, fontSize: 12.5))),
                      Text('$a/$b', style: TextStyle(color: p.text, fontSize: 12.5, fontWeight: FontWeight.w600, fontFeatures: AppType.tabular)),
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('$pct%', style: TextStyle(color: p.text, fontSize: wide ? 44 : 38, fontWeight: FontWeight.w700, letterSpacing: -1.5, fontFeatures: AppType.tabular)),
            Text('$done of $total done', style: TextStyle(color: p.muted, fontSize: 11.5)),
            const SizedBox(height: 4),
            SizedBox(
              width: 92,
              child: now.stones.isEmpty
                  ? SizedBox(height: 84, child: Center(child: Text('Tick a habit\nto stack a stone', textAlign: TextAlign.center, style: TextStyle(color: p.faint, fontSize: 11))))
                  : CairnStack(stones: now.stones, complete: now.complete, height: 84, scale: 1.6),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        for (final (i, day) in week.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: _DayPill(date: day.date, today: day.isToday, fraction: math.min(1.0, day.stones.length / math.max(1, _due(habits, day.date))))),
        ],
      ]),
    ]);
  }
}

class _DayPill extends StatelessWidget {
  const _DayPill({required this.date, required this.today, required this.fraction});
  final String date;
  final bool today;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final fg = today ? p.onAccent : p.text;
    return Semantics(
      label: '${_days[weekdayBit(date)]}${today ? ', today' : ''}: ${(fraction * 100).round()}% of habits',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: today ? p.accent : p.glass,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: today ? Colors.transparent : p.glassBorder),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Column(children: [
          Text(weekdayShort[weekdayBit(date)].substring(0, 3), style: TextStyle(color: fg.withValues(alpha: 0.7), fontSize: 10.5, fontWeight: FontWeight.w500)),
          const SizedBox(height: 5),
          SizedBox(
            width: 28,
            height: 28,
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: fraction, strokeWidth: 2.5, backgroundColor: fg.withValues(alpha: 0.15), color: today ? p.onAccent : p.accent2),
              Text('${parseIso(date).day}', style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      ),
    );
  }
}
