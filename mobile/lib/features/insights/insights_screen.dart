import 'package:flutter/material.dart';

import '../../core/bar_chart.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import 'insights_calc.dart';

/// Mood, energy, stress, sleep and spending over 7, 30 or 90 days, compared
/// with the period before, and patterns across trackers.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> with Loader {
  int _range = 7;
  Map<String, DailyEntry> _days = {};
  Map<String, num> _spent = {};
  List<Habit> _habits = [];
  List<HabitLog> _logs = [];
  String _currency = 'INR';
  final _today = todayIso();

  @override
  Future<void> fetch() async {
    final from = addDays(_today, -179);
    final r = await Future.wait([
      Api.instance.entries(from, _today),
      Api.instance.transactions(from, addDays(_today, 1)),
      Api.instance.habits(),
      Api.instance.habitLogs(addDays(_today, -89), _today),
      Api.instance.profile(),
    ]);
    _days = {for (final e in r[0] as List<DailyEntry>) e.date: e};
    _spent = {};
    for (final t in (r[1] as List<Txn>).where((t) => t.type == 'expense')) {
      _spent[t.date] = (_spent[t.date] ?? 0) + t.amount;
    }
    _habits = r[2] as List<Habit>;
    _logs = r[3] as List<HabitLog>;
    _currency = (r[4] as Profile).currency;
  }

  List<String> _dates(int offset) => [for (var i = _range - 1; i >= 0; i--) addDays(_today, -i - offset)];

  List<num?> _series(List<String> ds, num? Function(DailyEntry) f) => [for (final d in ds) _days[d] == null ? null : f(_days[d]!)];

  List<Pattern> _patterns() {
    final dates = [for (var i = 0; i < 90; i++) addDays(_today, -i)];
    final mood = <String, num>{}, energy = <String, num>{}, stress = <String, num>{};
    for (final d in dates) {
      final e = _days[d];
      if (e == null) continue;
      if (e.rating('mood') != null) mood[d] = e.rating('mood')!;
      if (e.rating('energy') != null) energy[d] = e.rating('energy')!;
      if (e.rating('stress') != null) stress[d] = e.rating('stress')!;
    }
    final flags = <String, Map<String, bool>>{};
    for (final h in _habits) {
      final done = {for (final l in _logs.where((l) => l.habitId == h.id && l.status == 'done')) l.date};
      flags['on days you ${h.kind == 'quit' ? 'kept to “${h.name}”' : 'do “${h.name}”'}'] = {for (final d in dates) if (h.isDue(d, weekdayBit(d))) d: done.contains(d)};
    }
    flags['after 7+ hours of sleep'] = {for (final d in dates) if (_days[d]?.sleepMin != null) d: _days[d]!.sleepMin! >= 420};
    flags['on days you walk 8,000+ steps'] = {for (final d in dates) if (_days[d]?.steps != null) d: _days[d]!.steps! >= 8000};
    final spends = dates.map((d) => _spent[d] ?? 0).toList()..sort();
    final bigSpend = spends.isEmpty ? 0 : spends[(spends.length * 0.8).floor().clamp(0, spends.length - 1)];
    if (bigSpend > 0) flags['on big spending days'] = {for (final d in dates) if (_days[d] != null) d: (_spent[d] ?? 0) >= bigSpend};
    flags['at weekends'] = {for (final d in dates) d: weekdayBit(d) == 0 || weekdayBit(d) == 6};
    final out = <Pattern>[];
    for (final f in flags.entries) {
      for (final (name, values) in [('mood', mood), ('energy', energy), ('stress', stress)]) {
        final p = compare(f.key, name, values, f.value);
        if (p != null) out.add(p);
      }
    }
    out.sort((a, b) => b.diff.abs().compareTo(a.diff.abs()));
    return out.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ds = _dates(0), prev = _dates(_range);
    final labels = [for (final d in ds) _range == 7 ? weekdayShort[weekdayBit(d)].substring(0, 1) : '${parseIso(d).day}/${parseIso(d).month}'];
    Widget compareRow(String name, num? Function(DailyEntry) f, {bool lowerBetter = false, String Function(num)? fmt}) {
      final now = mean(_series(ds, f).whereType<num>()), before = mean(_series(prev, f).whereType<num>());
      final show = fmt ?? (n) => n.toStringAsFixed(1);
      String change = '';
      Color c = p.muted;
      if (now != null && before != null && (now - before).abs() >= 0.05) {
        final up = now > before;
        change = '${up ? '↑' : '↓'} ${show((now - before).abs())}';
        c = (up != lowerBetter) ? p.good : p.bad;
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(name, style: TextStyle(color: p.text))),
          Text(now == null ? '—' : show(now), style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
          SizedBox(width: 70, child: Text(change, textAlign: TextAlign.right, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600))),
        ]),
      );
    }

    final patterns = loading ? <Pattern>[] : _patterns();
    final spentNow = ds.fold<num>(0, (s, d) => s + (_spent[d] ?? 0));
    final checkins = ds.where((d) => _days[d]?.hasCheckin ?? false).length;
    return AreaPage(
      title: 'Insights',
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                SegmentedButton<int>(
                  segments: const [ButtonSegment(value: 7, label: Text('7 days')), ButtonSegment(value: 30, label: Text('30 days')), ButtonSegment(value: 90, label: Text('90 days'))],
                  selected: {_range},
                  onSelectionChanged: (s) => setState(() => _range = s.first),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CardTitle('Compared with the $_range days before', trailing: Text('$checkins/$_range checked in', style: TextStyle(color: p.muted, fontSize: 12))),
                    compareRow('😊 Mood', (e) => e.rating('mood')),
                    compareRow('⚡ Energy', (e) => e.rating('energy')),
                    compareRow('🌡️ Stress', (e) => e.rating('stress'), lowerBetter: true),
                    compareRow('😴 Sleep', (e) => e.sleepMin == null ? null : e.sleepMin! / 60, fmt: (n) => '${n.toStringAsFixed(1)}h'),
                    compareRow('👟 Steps', (e) => e.steps, fmt: (n) => n.round().toString()),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [
                        Expanded(child: Text('💸 Spent', style: TextStyle(color: p.text))),
                        Text(formatMoney(spentNow, _currency), style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 70),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('What goes with a better day'),
                    if (patterns.isEmpty)
                      Text('Patterns appear after a few weeks of check-ins: at least 5 days with and without each thing.', style: TextStyle(color: p.muted, fontSize: 13)),
                    for (final x in patterns)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text((x.metric == 'stress') == (x.diff > 0) ? '⚠️' : '✨', style: const TextStyle(fontSize: 18)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(x.sentence, style: TextStyle(color: p.text, fontSize: 14)),
                              Text('${x.strength} · ${x.withN} days vs ${x.withoutN}', style: TextStyle(color: p.muted, fontSize: 11)),
                            ]),
                          ),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                _chart('Mood', BarChart(values: _series(ds, (e) => e.rating('mood')), labels: labels, color: const Color(0xFF22C55E))),
                _chart('Energy', BarChart(values: _series(ds, (e) => e.rating('energy')), labels: labels, color: const Color(0xFFF59E0B))),
                _chart('Stress', BarChart(values: _series(ds, (e) => e.rating('stress')), labels: labels, color: const Color(0xFFEF4444), lowerIsBetter: true)),
                _chart('Spending', BarChart(values: [for (final d in ds) _spent[d] ?? 0], labels: labels, color: p.accent2, format: (n) => formatMoney(n.round(), _currency))),
              ]),
            ),
    );
  }

  Widget _chart(String title, Widget chart) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [CardTitle(title), chart])),
      );
}
