import 'package:flutter/material.dart';

import '../../core/bar_chart.dart';
import '../../core/dates.dart';
import '../insights/chart_range.dart';
import '../pro/pro_gate.dart';
import '../weight/weight_goal_card.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';

/// Water, steps, sleep and weight against daily goals, with 7/30/90-day charts
/// (and a one-year view with Pro).
class HealthScreen extends StatefulWidget {
  const HealthScreen({super.key});
  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen> {
  int _range = 7;
  Goals? _goals;
  Object? _error;
  Map<String, DailyEntry> _byDate = {};
  final _today = todayIso();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final r = await Future.wait([Api.instance.goals(), Api.instance.entries(addDays(_today, -(yearRange - 1)), _today)]);
      if (!mounted) return;
      setState(() {
        _goals = r[0] as Goals;
        _byDate = {for (final e in r[1] as List<DailyEntry>) e.date: e};
      });
    } catch (e) {
      if (!mounted) return;
      if (_goals == null) return setState(() => _error = e);
      toast(context, "Couldn't refresh. Pull down to try again.");
    }
  }

  DailyEntry get _todayEntry => _byDate[_today] ?? DailyEntry(_today);

  Future<void> _save(Map<String, dynamic> f) async {
    try {
      await Api.instance.saveEntry(_today, f);
      await _load();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _water(int ml) async {
    try {
      await Api.instance.addWater(_today, ml);
      await _load();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _ask(String title, String unit, num? current, void Function(num) onSave, {bool decimal = false}) async {
    final c = TextEditingController(text: current?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.numberWithOptions(decimal: decimal), decoration: InputDecoration(suffixText: unit)),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))],
      ),
    );
    final v = num.tryParse(c.text.trim());
    if (ok == true && v != null) onSave(v);
  }

  Future<void> _editGoals() async {
    final g = _goals!;
    final water = TextEditingController(text: '${g.waterMl}');
    final steps = TextEditingController(text: '${g.steps}');
    final sleep = TextEditingController(text: (g.sleepMin / 60).toStringAsFixed(g.sleepMin % 60 == 0 ? 0 : 1));
    final weight = TextEditingController(text: g.weightKg?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Daily goals'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: water, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Water', suffixText: 'ml')),
          const SizedBox(height: 8),
          TextField(controller: steps, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Steps')),
          const SizedBox(height: 8),
          TextField(controller: sleep, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Sleep', suffixText: 'hours')),
          const SizedBox(height: 8),
          TextField(controller: weight, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Goal weight (optional)', suffixText: 'kg')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save'))],
      ),
    );
    if (ok != true) return;
    int clampInt(String s, int lo, int hi, int fallback) => (int.tryParse(s.trim()) ?? fallback).clamp(lo, hi);
    final w = num.tryParse(weight.text.trim());
    try {
      await Api.instance.saveGoals({
        'water_goal_ml': clampInt(water.text, 250, 10000, g.waterMl),
        'steps_goal': clampInt(steps.text, 500, 100000, g.steps),
        'sleep_goal_min': (((num.tryParse(sleep.text.trim()) ?? g.sleepMin / 60) * 60).round()).clamp(240, 720),
        'weight_goal_kg': w == null || w < 20 || w > 400 ? null : w,
      });
      await _load();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final g = _goals;
    final e = _todayEntry;
    final range = shownRange(_range);
    final week = range > freeChartDays;
    final dates = [for (var i = range - 1; i >= 0; i--) addDays(_today, -i)];
    final labels = week ? weekLabels(dates) : [for (final d in dates) range == 7 ? weekdayShort[weekdayBit(d)].substring(0, 1) : '${parseIso(d).day}/${parseIso(d).month}'];
    // Days, or weekly averages for the one-year view.
    List<num?> series(num? Function(DailyEntry) f) {
      final daily = [for (final d in dates) _byDate[d] == null ? null : f(_byDate[d]!)];
      return week ? weekly(daily) : daily;
    }
    final weights = series((x) => x.weightKg);
    final lastWeight = _byDate.values.where((x) => x.weightKg != null).firstOrNull?.weightKg;

    Widget tile(String emoji, String label, String value, String? goal, double? progress, VoidCallback onTap) => Expanded(
          child: GlassCard(
            onTap: onTap,
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$emoji  $label', style: TextStyle(color: p.muted, fontSize: 12)),
              const SizedBox(height: 4),
              Text(value, style: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w700)),
              if (goal != null) Text(goal, style: TextStyle(color: p.muted, fontSize: 11)),
              if (progress != null) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: progress.clamp(0, 1), minHeight: 5, backgroundColor: p.surface2, color: progress >= 1 ? p.good : p.accent),
                ),
              ],
            ]),
          ),
        );

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Health'), actions: [if (g != null) TextButton(onPressed: _editGoals, child: const Text('Goals'))]),
      body: Aurora(
        child: g == null
            ? (_error == null ? const Center(child: CircularProgressIndicator()) : Center(child: Padding(padding: const EdgeInsets.all(16), child: LoadError(error: _error, onRetry: _load))))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                  IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    tile('💧', 'Water', '${((e.waterMl ?? 0) / 1000).toStringAsFixed(2)} L', 'of ${(g.waterMl / 1000).toStringAsFixed(1)} L', (e.waterMl ?? 0) / g.waterMl, () => _water(250)),
                    const SizedBox(width: 10),
                    tile('👟', 'Steps', e.steps == null ? '—' : formatCount(e.steps!), 'of ${formatCount(g.steps)}', (e.steps ?? 0) / g.steps, () => _ask('Steps today', 'steps', e.steps, (v) => _save({'steps': v.round().clamp(0, 200000)}))),
                  ])),
                  const SizedBox(height: 10),
                  IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    tile('😴', 'Sleep', e.sleepMin == null ? '—' : _hm(e.sleepMin!), 'of ${_hm(g.sleepMin)}', e.sleepMin == null ? null : e.sleepMin! / g.sleepMin, () => toast(context, 'Log sleep in the check-in or quick log')),
                    const SizedBox(width: 10),
                    tile('⚖️', 'Weight', e.weightKg == null ? (lastWeight == null ? '—' : '$lastWeight kg') : '${e.weightKg} kg', g.weightKg == null ? 'Tap to log today' : 'Goal ${g.weightKg} kg', null,
                        () => _ask('Weight today', 'kg', e.weightKg ?? lastWeight, decimal: true, (v) {
                              if (v < 20 || v > 400) return toast(context, 'Weight should be 20 to 400 kg');
                              _save({'weight_kg': (v * 100).round() / 100});
                            })),
                  ])),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, children: [
                    ActionChip(avatar: const Text('💧'), label: const Text('+1 glass'), onPressed: () => _water(250)),
                    ActionChip(avatar: const Text('🍶'), label: const Text('+500 ml'), onPressed: () => _water(500)),
                    if ((e.waterMl ?? 0) > 0) ActionChip(label: const Text('Undo glass'), onPressed: () => _water(-250)),
                  ]),
                  const SizedBox(height: 12),
                  WeightGoalCard(key: ValueKey('wg${e.weightKg}'), compact: true),
                  const SizedBox(height: 14),
                  ChartRangePicker(value: _range, onChanged: (n) => setState(() => _range = n)),
                  const SizedBox(height: 12),
                  _chartCard('Water', BarChart(values: series((x) => x.waterMl), goal: g.waterMl, labels: labels, color: const Color(0xFF0EA5E9), format: (n) => '${(n / 1000).toStringAsFixed(2)} L')),
                  _chartCard('Steps', BarChart(values: series((x) => x.steps), goal: g.steps, labels: labels, format: (n) => formatCount(n.round()))),
                  _chartCard('Sleep', BarChart(values: series((x) => x.sleepMin), goal: g.sleepMin, labels: labels, color: const Color(0xFF8B5CF6), format: (n) => _hm(n.round()))),
                  if (weights.any((w) => w != null))
                    _chartCard(
                      'Weight',
                      BarChart(
                        line: true,
                        values: weights,
                        goal: g.weightKg,
                        lowerIsBetter: g.weightKg != null && lastWeight != null && g.weightKg! < lastWeight,
                        labels: labels,
                        color: const Color(0xFFF59E0B),
                        format: (n) => '${n.toStringAsFixed(1)} kg',
                      ),
                    ),
                ]),
              ),
      ),
    );
  }

  Widget _chartCard(String title, Widget chart) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GlassCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [CardTitle(title), chart])),
      );
}

String _hm(int min) => '${min ~/ 60}h ${(min % 60).toString().padLeft(2, '0')}m';
