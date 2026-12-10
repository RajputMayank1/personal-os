import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../goals/goals_screen.dart';
import '../life/life_calc.dart';
import '../life/life_screen.dart';
import '../money/plan_screen.dart';
import '../travel/travel_screen.dart';

class _Item {
  _Item(this.days, this.emoji, this.title, this.when, this.open);
  final int days;
  final String emoji;
  final String title;
  final String when;
  final Widget Function() open;
}

String _when(int d) => d < 0
    ? '${-d}d late'
    : d == 0
    ? 'Today'
    : d == 1
    ? 'Tomorrow'
    : 'In $d days';

/// What's close on the calendar from the other areas: renewals, birthdays,
/// bills to confirm, the next trip and goals near their date. Hidden when empty.
class ComingUp extends StatefulWidget {
  const ComingUp({super.key, required this.currency});
  final String currency;

  @override
  State<ComingUp> createState() => _ComingUpState();
}

class _ComingUpState extends State<ComingUp> {
  List<_Item> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
    Prefs.hidden.addListener(_load);
  }

  @override
  void dispose() {
    Prefs.hidden.removeListener(_load);
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _safe(String module, Future<List<Map<String, dynamic>>> Function() f) async {
    if (!Prefs.shows(module)) return const [];
    try {
      return await f();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _load() async {
    final t = todayIso();
    final r = await Future.wait([
      _safe('life', () => Rows.instance.list('life_items', eq: {'archived': false})),
      _safe('life', () => Rows.instance.list('people')),
      _safe('money', () => Rows.instance.list('recurring_rules', eq: {'paused': false})),
      _safe('travel', () => Rows.instance.list('trips', gteColumn: 'end_date', gteValue: t)),
      _safe('goals', () => Rows.instance.list('goals', eq: {'status': 'active'})),
    ]);
    final items = <_Item>[];
    for (final i in r[0]) {
      final d = parseIso(i['due_date'] as String).difference(parseIso(t)).inDays;
      if (d >= -30 && d <= ((i['remind_days'] as num?)?.toInt() ?? 30)) items.add(_Item(d, '🗂️', '${i['title']}', d < 0 ? 'Expired' : _when(d), () => const LifeScreen()));
    }
    for (final p in r[1]) {
      final b = nextBirthday(p, t);
      if (b != null && b.$1 <= 14) items.add(_Item(b.$1, '🎂', "${p['name']}'s birthday${b.$2 == null ? '' : ' (${b.$2})'}", _when(b.$1), () => const LifeScreen()));
    }
    for (final b in r[2]) {
      if (b['auto_add'] == true) continue;
      final d = parseIso(b['next_due'] as String).difference(parseIso(t)).inDays;
      if (d <= 3) items.add(_Item(d, '🔁', '${b['name']} to pay', _when(d), () => PlanScreen(currency: widget.currency)));
    }
    for (final tr in r[3]) {
      final d = parseIso(tr['start_date'] as String).difference(parseIso(t)).inDays;
      if (d <= 60) items.add(_Item(d, '✈️', '${tr['name']}', d <= 0 ? 'On now' : _when(d), () => const TravelScreen()));
    }
    for (final g in r[4]) {
      final due = g['target_date'] as String?;
      if (due == null) continue;
      final d = parseIso(due).difference(parseIso(t)).inDays;
      if (d <= 30) items.add(_Item(d, '🎯', '${g['title']}', _when(d), () => const GoalsScreen()));
    }
    items.sort((a, b) => a.days.compareTo(b.days));
    if (mounted) setState(() => _items = items.take(5).toList());
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CardTitle('Coming up'),
            for (final i in _items)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => i.open())).then((_) => _load()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Text(i.emoji, style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          i.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.text, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Pill(
                        i.when,
                        color: i.days < 0
                            ? p.bad
                            : i.days <= 3
                            ? p.warn
                            : p.accent,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
