import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../checkin/checkin_screen.dart';

const _faces = ['😞', '🙁', '😐', '🙂', '😄'];

/// The last 42 days at a glance; open any day to fill it in or edit it.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Map<String, DailyEntry>? _byDate;
  final _today = todayIso();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Object? _error;
  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final list = await Api.instance.entries(addDays(_today, -41), _today);
      if (mounted) setState(() => _byDate = {for (final e in list) e.date: e});
    } catch (e) {
      if (!mounted) return;
      if (_byDate == null) return setState(() => _error = e);
      toast(context, "Couldn't refresh. Pull down to try again.");
    }
  }

  Future<void> _open(String date) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckinScreen(date: date)));
    if (saved == true) _load();
  }

  Color _moodColor(Palette p, int? mood) => switch (mood) {
        null => p.surface2,
        1 => const Color(0xFFEF4444),
        2 => const Color(0xFFF97316),
        // An okay day is a colour too; grey is for days with no check-in.
        3 => const Color(0xFFEAB308),
        4 => const Color(0xFF84CC16),
        _ => const Color(0xFF22C55E),
      };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final byDate = _byDate;
    // Six full weeks ending this week, Monday first.
    final todayD = parseIso(_today);
    final end = addDays(_today, 7 - todayD.weekday);
    final start = addDays(end, -41);
    final days = [for (var i = 0; i < 42; i++) addDays(start, i)];
    final logged = byDate?.values.where((e) => e.hasCheckin).length ?? 0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('History')),
      body: Aurora(
        child: byDate == null
            ? (_error == null ? const Center(child: CircularProgressIndicator()) : Center(child: Padding(padding: const EdgeInsets.all(16), child: LoadError(error: _error, onRetry: _load))))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CardTitle('Last 6 weeks', trailing: Text('$logged check-ins', style: TextStyle(color: p.muted, fontSize: 12))),
                      Row(children: [for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Text(d, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 11)))]),
                      const SizedBox(height: 6),
                      GridView.count(
                        crossAxisCount: 7,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                        children: [
                          for (final d in days)
                            () {
                              final future = d.compareTo(_today) > 0;
                              final mood = byDate[d]?.rating('mood');
                              return GestureDetector(
                                onTap: future ? null : () => _open(d),
                                child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    color: future ? Colors.transparent : _moodColor(p, mood).withValues(alpha: mood == null ? 0.6 : 0.85),
                                    border: d == _today ? Border.all(color: p.accent, width: 2) : null,
                                  ),
                                  child: Text('${parseIso(d).day}', style: TextStyle(fontSize: 12, color: future ? p.muted.withValues(alpha: 0.4) : mood == null ? p.muted : mood == 3 || mood == 4 ? const Color(0xFF1C1D1B) : Colors.white, fontWeight: FontWeight.w600)),
                                ),
                              );
                            }(),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: Text('Tap a day to fill it in or edit it.', style: TextStyle(color: p.muted, fontSize: 12))),
                        Text('Low', style: TextStyle(color: p.faint, fontSize: 11)),
                        for (var m = 1; m <= 5; m++)
                          Container(width: 10, height: 10, margin: EdgeInsets.only(left: m == 1 ? 6 : 3), decoration: BoxDecoration(color: _moodColor(p, m), borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 6),
                        Text('Great', style: TextStyle(color: p.faint, fontSize: 11)),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  for (final d in [for (var i = 0; i < 42; i++) addDays(_today, -i)])
                    if (byDate[d] != null) _DayRow(entry: byDate[d]!, onTap: () => _open(d)),
                ]),
              ),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.entry, required this.onTap});
  final DailyEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final e = entry;
    final mood = e.rating('mood');
    final bits = [
      if (mood != null) 'Mood $mood/5',
      if (e.sleepMin != null) 'Slept ${e.sleepMin! ~/ 60}h${e.sleepMin! % 60 == 0 ? '' : ' ${e.sleepMin! % 60}m'}',
      if (e.steps != null) '${formatCount(e.steps!)} steps',
      if (e.waterMl != null) '${(e.waterMl! / 1000).toStringAsFixed(1)} L water',
    ];
    final note = e.text('went_well') ?? e.text('note') ?? e.text('grateful_for');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(mood == null ? '📅' : _faces[mood - 1], style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(longDate(e.date), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              if (bits.isNotEmpty) Text(bits.join(' · '), style: TextStyle(color: p.muted, fontSize: 12)),
              if (note != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text, fontSize: 13))),
            ]),
          ),
        ]),
      ),
    );
  }
}
