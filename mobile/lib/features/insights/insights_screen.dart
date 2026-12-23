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
import '../pro/pro_gate.dart';
import '../patterns/patterns_data.dart';
import 'chart_range.dart';
import 'cross_life.dart';
import 'cross_life_card.dart';
import 'insights_calc.dart';

/// Mood, energy, stress, sleep and spending over 7, 30 or 90 days (or a year
/// with Pro), compared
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
    // Two years, so the one-year view can compare with the year before.
    final from = addDays(_today, -(2 * yearRange - 1));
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

  int get _shown => shownRange(_range);
  bool get _week => _shown > freeChartDays;

  List<String> _dates(int offset) => [for (var i = _shown - 1; i >= 0; i--) addDays(_today, -i - offset)];

  /// What a chart draws: days, or weekly averages for the one-year view.
  List<num?> _bars(List<num?> daily) => _week ? weekly(daily) : daily;

  List<num?> _series(List<String> ds, num? Function(DailyEntry) f) => [for (final d in ds) _days[d] == null ? null : f(_days[d]!)];

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ds = _dates(0), prev = _dates(_shown);
    final labels = _week ? weekLabels(ds) : [for (final d in ds) _shown == 7 ? weekdayShort[weekdayBit(d)].substring(0, 1) : '${parseIso(d).day}/${parseIso(d).month}'];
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
    final spentBefore = prev.fold<num>(0, (s, d) => s + (_spent[d] ?? 0));
    final checkins = ds.where((d) => _days[d]?.hasCheckin ?? false).length;
    final header = widget.header;
    final list = RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: EdgeInsets.fromLTRB(16, header == null ? 4 : 12, 16, header == null ? 40 : 120), children: [
                ...?header,
                if (loading && header != null) Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: waiting),
                if (!loading) ...[
                ChartRangePicker(value: _range, onChanged: (n) => setState(() => _range = n)),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CardTitle(_week ? 'Against the year before' : 'Against the $_shown days before', trailing: Text('$checkins/$_shown checked in', style: TextStyle(color: p.muted, fontSize: 12))),
                    compareRow('😊 Mood', (e) => e.rating('mood')),
                    compareRow('⚡ Energy', (e) => e.rating('energy')),
                    compareRow('🌡️ Stress', (e) => e.rating('stress'), lowerBetter: true),
                    compareRow('😴 Sleep', (e) => e.sleepMin == null ? null : e.sleepMin! / 60, fmt: (n) => '${n.toStringAsFixed(1)}h'),
                    compareRow('👟 Steps', (e) => e.steps, fmt: (n) => formatCount(n.round())),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [
                        Expanded(child: Text('💸 Spent', style: TextStyle(color: p.text))),
                        Text(formatMoney(spentNow, _currency), style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
                        SizedBox(
                          width: 70,
                          child: spentBefore == 0 || spentNow == spentBefore
                              ? null
                              : Text(
                                  '${spentNow > spentBefore ? '↑' : '↓'} ${((spentNow - spentBefore).abs() / spentBefore * 100).round()}%',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(color: spentNow > spentBefore ? p.bad : p.good, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                        ),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                LifeLinksCard(data: _links),
                const SizedBox(height: 12),
                PatternsCard(data: _patterns),
                const SizedBox(height: 12),
                _chart('Mood', BarChart(values: _bars(_series(ds, (e) => e.rating('mood'))), labels: labels, color: const Color(0xFF22C55E))),
                _chart('Energy', BarChart(values: _bars(_series(ds, (e) => e.rating('energy'))), labels: labels, color: const Color(0xFFF59E0B))),
                _chart('Stress', BarChart(values: _bars(_series(ds, (e) => e.rating('stress'))), labels: labels, color: const Color(0xFFEF4444), lowerIsBetter: true)),
                _chart(_week ? 'Spending, daily average' : 'Spending', BarChart(values: _bars([for (final d in ds) _spent[d] ?? 0]), labels: labels, color: p.accent2, format: (n) => formatMoney(n.round(), _currency))),
                ],
              ]),
            );
    if (header != null) return list;
    return AreaPage(title: 'Insights', body: loading ? waiting : list);
  }

  Widget _chart(String title, Widget chart) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [CardTitle(title), chart])),
      );
}
