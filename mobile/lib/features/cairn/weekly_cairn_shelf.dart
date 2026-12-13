import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../habits/habits_store.dart';
import 'cairn_calc.dart';
import 'cairn_stack.dart';

const _dayNames = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/// The Daily Cairn shelf: seven small cairns, one per day of the last week,
/// each stone a habit you finished. Tap a day to see its stack.
class WeeklyCairnShelf extends StatefulWidget {
  const WeeklyCairnShelf({super.key, required this.store});
  final HabitsStore store;

  @override
  State<WeeklyCairnShelf> createState() => _WeeklyCairnShelfState();
}

class _WeeklyCairnShelfState extends State<WeeklyCairnShelf> {
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final s = widget.store;
    final week = cairnWeek(s.habits, s.logs, s.today);
    final total = cairnStones(week);
    final picked = week.where((d) => d.date == _picked).firstOrNull;
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('This week', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: p.text))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(999), border: Border.all(color: p.accent.withValues(alpha: 0.22))),
            child: Text('$total stacked', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.text, fontFeatures: AppType.tabular)),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final (i, d) in week.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: d.date == _picked,
                label: '${_dayNames[weekdayBit(d.date)]}${d.isToday ? ', today' : ''}: ${_stonesLabel(d.stones.length)}${d.complete ? ', every habit done' : ''}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _picked = _picked == d.date ? null : d.date),
                  child: CairnStack(key: ValueKey(d.date), stones: d.stones, complete: d.complete, intro: true, introDelay: Duration(milliseconds: 40 * i)),
                ),
              ),
            ),
        ]),
        Container(height: 1, color: dark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFF0F172A).withValues(alpha: 0.10)),
        const SizedBox(height: 6),
        ExcludeSemantics(
          child: Row(children: [
            for (final d in week)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _picked = _picked == d.date ? null : d.date),
                  child: Column(children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(color: d.date == _picked ? p.accent.withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        weekdayShort[weekdayBit(d.date)].substring(0, 1),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: d.isToday || d.date == _picked ? FontWeight.w700 : FontWeight.w500,
                          color: d.isToday ? p.accent : p.text.withValues(alpha: d.date == _picked ? 0.9 : 0.44),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, color: d.isToday ? p.accent : Colors.transparent)),
                  ]),
                ),
              ),
          ]),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: picked == null
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    total == 0 ? 'Finish a habit to place your first stone.' : 'Stones on ${cairnActiveDays(week)} of 7 days · tap a day to see its stack',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                )
              : Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(color: p.glass, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.glassBorder)),
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: '${weekdayShort[weekdayBit(picked.date)]} · ${_stonesLabel(picked.stones.length)}${picked.stones.isEmpty ? '' : ': '}',
                        style: TextStyle(fontWeight: FontWeight.w600, color: p.text, fontFeatures: AppType.tabular),
                      ),
                      if (picked.stones.isEmpty) TextSpan(text: '  a rest day', style: TextStyle(color: p.muted)),
                      for (final (i, st) in picked.stones.indexed)
                        TextSpan(
                          text: '${i > 0 ? ' · ' : ''}${st.emoji == null ? '' : '${st.emoji} '}${st.name}',
                          style: TextStyle(color: Color.lerp(p.text, cairnHue(st.domain, dark), 0.35)),
                        ),
                      if (picked.complete) TextSpan(text: '  ✨', style: TextStyle(color: p.muted)),
                    ]),
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),
                ),
        ),
      ]),
    );
  }
}

String _stonesLabel(int n) => '$n ${n == 1 ? 'stone' : 'stones'}';
