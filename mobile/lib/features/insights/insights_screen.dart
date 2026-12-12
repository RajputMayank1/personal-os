import 'package:flutter/material.dart';

import '../../core/bar_chart.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../patterns/patterns_card.dart';
import '../patterns/patterns_data.dart';
import 'cross_life.dart';
import 'cross_life_card.dart';
import 'insights_calc.dart';

/// Mood, energy, stress, sleep and spending over 7, 30 or 90 days, compared
/// with the period before, and patterns across trackers.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key, this.header});

  /// Set when shown as a bottom tab: these go on top, and there's no app bar.
  final List<Widget>? header;
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> with Loader {
  int _range = 7;
  Map<String, DailyEntry> _days = {};
  Map<String, num> _spent = {};
  String _currency = 'INR';
  final _today = todayIso();
  PatternContext? _patterns;
  LifeLinks? _links;

  @override
  Future<void> fetch() async {
    final from = addDays(_today, -179);
    final r = await Future.wait([
      Api.instance.entries(from, _today),
      Api.instance.transactions(from, addDays(_today, 1)),
      Api.instance.profile(),
    ]);
    _days = {for (final e in r[0] as List<DailyEntry>) e.date: e};
    _spent = {};
    for (final t in (r[1] as List<Txn>).where((t) => t.type == 'expense')) {
      _spent[t.date] = (_spent[t.date] ?? 0) + t.amount;
    }
    _currency = (r[2] as Profile).currency;
    clearLifeLinks();
    final rp = await Future.wait<Object?>([
      loadPatterns().then<Object?>((v) => v, onError: (_) => null),
      loadLifeLinks().then<Object?>((v) => v, onError: (_) => null),
    ]);
    _patterns = rp[0] as PatternContext?;
    _links = rp[1] as LifeLinks?;
  }

  List<String> _dates(int offset) => [for (var i = _range - 1; i >= 0; i--) addDays(_today, -i - offset)];

  List<num?> _series(List<String> ds, num? Function(DailyEntry) f) => [for (final d in ds) _days[d] == null ? null : f(_days[d]!)];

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

    final spentNow = ds.fold<num>(0, (s, d) => s + (_spent[d] ?? 0));
    final checkins = ds.where((d) => _days[d]?.hasCheckin ?? false).length;
    final header = widget.header;
    final list = RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: EdgeInsets.fromLTRB(16, header == null ? 4 : 12, 16, header == null ? 40 : 120), children: [
                ...?header,
                if (loading && header != null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
                if (!loading) ...[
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
                LifeLinksCard(data: _links),
                const SizedBox(height: 12),
                PatternsCard(data: _patterns),
                const SizedBox(height: 12),
                _chart('Mood', BarChart(values: _series(ds, (e) => e.rating('mood')), labels: labels, color: const Color(0xFF22C55E))),
                _chart('Energy', BarChart(values: _series(ds, (e) => e.rating('energy')), labels: labels, color: const Color(0xFFF59E0B))),
                _chart('Stress', BarChart(values: _series(ds, (e) => e.rating('stress')), labels: labels, color: const Color(0xFFEF4444), lowerIsBetter: true)),
                _chart('Spending', BarChart(values: [for (final d in ds) _spent[d] ?? 0], labels: labels, color: p.accent2, format: (n) => formatMoney(n.round(), _currency))),
                ],
              ]),
            );
    if (header != null) return list;
    return AreaPage(title: 'Insights', body: loading ? const Center(child: CircularProgressIndicator()) : list);
  }

  Widget _chart(String title, Widget chart) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [CardTitle(title), chart])),
      );
}
