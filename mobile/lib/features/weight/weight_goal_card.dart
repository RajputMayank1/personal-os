import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'weight_calc.dart';

/// Weight goal, as on the website's Food page: a calorie target from your
/// body details and pace, progress from your weigh-ins, and how the last
/// week of logged food lines up.
class WeightGoalCard extends StatefulWidget {
  const WeightGoalCard({super.key, this.compact = false, this.onChanged});
  final bool compact;
  final VoidCallback? onChanged;
  @override
  State<WeightGoalCard> createState() => _WeightGoalCardState();
}

class _WeightGoalCardState extends State<WeightGoalCard> {
  bool _loading = true;
  WeightGoal? _goal;
  WeightGoal _details = const WeightGoal(kind: 'lose');
  num? _calorieGoal;
  num? _latestKg;
  num? _proteinGoal;
  GoalProgress? _progress;
  CalorieTarget? _target;
  ({int days, int? avg, int onTarget, double? impliedKg}) _intake = (days: 0, avg: null, onTarget: 0, impliedKg: null);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final today = todayIso();
    try {
      final settings = await Rows.instance.list('user_settings');
      final s = settings.isEmpty ? <String, dynamic>{} : settings.first;
      final details = WeightGoal.fromSettings(s);
      final goal = s['weight_goal_kind'] != null ? details : null;
      final sd = goal?.startDate;
      final from = sd != null && sd.compareTo(addDays(today, -90)) < 0 ? (sd.compareTo(addDays(today, -730)) > 0 ? sd : addDays(today, -730)) : addDays(today, -90);
      final weekStart = addDays(today, -6);
      final r = await Future.wait([
        Rows.instance.list('daily_entries', gteColumn: 'entry_date', gteValue: from, order: 'entry_date'),
        Rows.instance.list('meals', gteColumn: 'eaten_on', gteValue: weekStart),
      ]);
      final weighIns = <WeighIn>[
        for (final e in r[0])
          if (e['weight_kg'] != null && '${e['entry_date']}'.compareTo(today) <= 0) (date: '${e['entry_date']}', kg: asNum(e['weight_kg'])),
      ];
      final latest = weighIns.isEmpty ? null : weighIns.last.kg;
      final calorieGoal = asNumOrNull(s['calorie_goal']);
      final target = goal == null ? null : calorieTarget(goal, latest ?? goal.startKg, today);
      final byDay = <String, num>{};
      for (final m in r[1]) {
        if (m['calories'] != null) byDay['${m['eaten_on']}'] = (byDay['${m['eaten_on']}'] ?? 0) + asNum(m['calories']);
      }
      final week = [for (var i = 0; i < 7; i++) (date: addDays(weekStart, i), calories: byDay[addDays(weekStart, i)])];
      final forIntake = week.where((d) => d.date != today || (d.calories ?? 0) > (calorieGoal ?? double.infinity)).toList();
      if (!mounted) return;
      setState(() {
        _goal = goal;
        _details = details;
        _calorieGoal = calorieGoal;
        _proteinGoal = asNumOrNull(s['protein_goal_g']);
        _latestKg = latest;
        _progress = goal == null ? null : goalProgress(goal, weighIns, today);
        _target = target;
        _intake = goal == null ? _intake : intakeSummary(forIntake, goal.kind, calorieGoal, target?.maintenance);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _num(num? v) => v == null ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');
  String _signed(num v) => '${v > 0 ? '+' : v < 0 ? '−' : ''}${_num(v.abs())}';
  String _kcal(num v) => v.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+\d$)'), (m) => '${m[1]},');
  String _short(String d) {
    final x = parseIso(d);
    return '${x.day} ${monthNames[x.month - 1].substring(0, 3)}';
  }

  Future<void> _edit() async {
    final d = _details;
    final today = todayIso();
    final v = await showFormSheet(
      context,
      title: _goal == null ? 'Set a weight goal' : 'Weight goal',
      saveLabel: 'Save goal',
      initial: {
        'kind': _goal?.kind ?? 'lose',
        'current_kg': _latestKg,
        'target_kg': d.targetKg,
        'rate': '${d.rateKg}',
        'height_cm': d.heightCm,
        'birth_year': d.birthYear,
        'sex': d.sex,
        'activity': d.activity,
      },
      fields: [
        FormFieldSpec('kind', 'Goal', kind: FieldKind.choice, required: true, options: {for (final k in goalKinds) k.$1: '${k.$3} ${k.$2}'}),
        const FormFieldSpec('current_kg', 'Your weight now', kind: FieldKind.number, required: true, suffix: 'kg', min: 20, max: 400),
        const FormFieldSpec('target_kg', 'Goal weight', kind: FieldKind.number, suffix: 'kg', min: 20, max: 400, hint: 'Not needed to stay where you are'),
        const FormFieldSpec('rate', 'Pace', kind: FieldKind.choice, options: {'0.25': '0.25 kg a week', '0.5': '0.5 kg a week', '0.75': '0.75 kg a week (losing)', '1': '1 kg a week (losing)'}),
        const FormFieldSpec('height_cm', 'Height', kind: FieldKind.number, required: true, suffix: 'cm', decimals: false, min: 100, max: 250),
        const FormFieldSpec('birth_year', 'Year you were born', kind: FieldKind.number, required: true, decimals: false, min: 1900, max: 2100),
        const FormFieldSpec('sex', 'Body', kind: FieldKind.choice, required: true, options: {'male': 'Male', 'female': 'Female'}),
        FormFieldSpec('activity', 'How active you are', kind: FieldKind.choice, required: true, options: {for (final a in activityLevels) a.$1: a.$2}),
        const FormFieldSpec('calorie_goal', 'Your own calories a day', kind: FieldKind.number, decimals: false, min: 500, max: 10000, hint: 'Leave empty to use the suggestion'),
      ],
    );
    if (v == null || !mounted) return;
    final kind = v['kind'] as String;
    final cur = v['current_kg'] as num;
    final rawTarget = v['target_kg'] as num?;
    final rate = kind == 'maintain' ? 0 : num.tryParse('${v['rate'] ?? ''}') ?? 0;
    String? err;
    if (kind != 'maintain' && rawTarget == null) err = 'Enter the weight you want to reach';
    if (kind == 'lose' && rawTarget != null && rawTarget >= cur) err = 'To lose weight, the goal must be below your weight now';
    if (kind == 'gain' && rawTarget != null && rawTarget <= cur) err = 'To gain weight, the goal must be above your weight now';
    if (kind != 'maintain' && rate <= 0) err = 'Pick a pace';
    if (kind == 'gain' && rate > 0.5) err = 'Gaining faster than 0.5 kg a week is mostly fat. Pick 0.25 or 0.5.';
    if (err != null) return toast(context, err);

    final targetKg = kind == 'maintain' ? (rawTarget ?? cur) : rawTarget!;
    final changed = _goal == null || _goal!.kind != kind || _goal!.targetKg != targetKg || _goal!.startDate == null;
    final goal = WeightGoal(
      kind: kind,
      targetKg: targetKg,
      startKg: changed ? cur : _goal!.startKg,
      startDate: changed ? today : _goal!.startDate,
      rateKg: rate,
      heightCm: v['height_cm'] as num,
      birthYear: v['birth_year'] as num,
      sex: v['sex'] as String,
      activity: v['activity'] as String,
    );
    final suggested = calorieTarget(goal, cur, today);
    final calories = (v['calorie_goal'] as num?) ?? suggested?.target;
    final protein = _proteinGoal ?? (((kind == 'maintain' ? 1.2 : 1.6) * targetKg).round()).clamp(0, 250);
    final ok = await attempt(context, () async {
      if (_latestKg != cur) await Api.instance.saveEntry(today, {'weight_kg': cur});
      await Rows.instance.update('user_settings', {}, {
        'weight_goal_kind': goal.kind,
        'weight_goal_kg': goal.targetKg,
        'weight_goal_start_kg': goal.startKg,
        'weight_goal_start_date': goal.startDate,
        'weight_goal_rate_kg': goal.rateKg,
        'height_cm': goal.heightCm,
        'birth_year': goal.birthYear,
        'sex': goal.sex,
        'activity_level': goal.activity,
        'calorie_goal': calories?.round(),
        'protein_goal_g': protein,
      });
    }, done: calories != null ? 'Goal saved. Aim for about ${_kcal(calories)} kcal a day' : 'Goal saved');
    if (ok) {
      _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _stop() async {
    final ok = await attempt(context, () => Rows.instance.update('user_settings', {}, {'weight_goal_kind': null, 'weight_goal_start_kg': null, 'weight_goal_start_date': null, 'weight_goal_rate_kg': null}), done: 'Weight goal stopped');
    if (ok) _load();
  }

  Widget _tile(String label, String value, String? sub) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: p.surface2.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: p.muted, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(color: p.text, fontSize: 17, fontWeight: FontWeight.w700)),
        if (sub != null) Text(sub, style: TextStyle(color: p.muted, fontSize: 11)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (_loading) return const SizedBox.shrink();
    final goal = _goal;
    if (goal == null) {
      return GlassCard(
        onTap: _edit,
        child: Row(children: [
          GradientIcon('🎯', colors: [p.accent, p.good], size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Set a weight goal', style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
              Text('Lose, gain or keep your weight, with a daily calorie target from what you log', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
          Icon(Icons.chevron_right, color: p.muted),
        ]),
      );
    }
    final pr = _progress;
    final kind = goalKinds.firstWhere((k) => k.$1 == goal.kind);
    final tone = switch (pr?.status) { 'reached' || 'ahead' || 'on_track' || 'steady' => p.good, 'behind' || 'drifting' => p.warn, 'wrong_way' => p.bad, _ => p.muted };
    final t = _target;
    final tiles = [
      _tile('Weight now', pr != null ? '${_num(pr.currentKg)} kg' : '—', pr != null ? '${_signed(pr.changeKg)} kg since ${_short(goal.startDate ?? pr.lastWeighIn)}' : null),
      _tile('Calories a day', _calorieGoal != null ? _kcal(_calorieGoal!) : '—', t == null ? null : (t.delta == 0 ? 'keeps weight steady' : '${_signed(t.delta)} vs ${_kcal(t.maintenance)} to stay put')),
      if (!widget.compact) ...[
        _tile('Last 7 days', _intake.avg != null ? '${_kcal(_intake.avg!)} avg' : '—', _intake.days > 0 ? 'on target ${_intake.onTarget} of ${_intake.days} ${_intake.days == 1 ? 'day' : 'days'}' : 'log meals to see this'),
        _tile(
          pr?.etaDate != null ? 'At this rate' : 'Planned finish',
          pr?.etaDate != null ? _short(pr!.etaDate!) : pr?.planDate != null ? _short(pr!.planDate!) : '—',
          pr?.trendKg != null ? '${_signed(pr!.trendKg!)} kg a week lately' : goal.kind == 'maintain' ? 'no end date' : 'needs a week of weigh-ins',
        ),
      ],
    ];
    final implied = _intake.impliedKg;
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle('${kind.$3} Weight goal', trailing: widget.compact ? null : PopupMenuButton<String>(
          icon: Icon(Icons.more_horiz, color: p.muted),
          onSelected: (v) => v == 'edit' ? _edit() : _stop(),
          itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Change goal')), PopupMenuItem(value: 'stop', child: Text('Stop the goal'))],
        )),
        if (pr != null) ...[
          Text(progressLine(goal, pr), style: TextStyle(color: tone, fontWeight: FontWeight.w600, fontSize: 13)),
          if (goal.kind != 'maintain' && pr.targetKg != null) ...[
            const SizedBox(height: 10),
            Bar(pr.pct / 100, height: 10),
            const SizedBox(height: 4),
            DefaultTextStyle(
              style: TextStyle(color: p.muted, fontSize: 11),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Start ${_num(pr.startKg)} kg'), Text('${pr.pct}%'), Text('Goal ${_num(pr.targetKg)} kg')]),
            ),
          ],
        ] else
          Text('${kind.$3} ${kind.$2}. Add a weigh-in on Health and your progress will show here.', style: TextStyle(color: p.muted, fontSize: 13)),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 8) / 2;
          return Wrap(spacing: 8, runSpacing: 8, children: [for (final x in tiles) SizedBox(width: w, child: x)]);
        }),
        if (!widget.compact && implied != null && _intake.days >= 3 && goal.kind != 'maintain') ...[
          const SizedBox(height: 10),
          Text(
            'What you ate this week works out to about ${_signed(implied)} kg a week ${(goal.kind == 'lose' ? implied <= -goal.rateKg * 0.8 : implied >= goal.rateKg * 0.8) ? 'which matches your pace.' : 'against your pace of ${goal.kind == 'lose' ? '−' : '+'}${_num(goal.rateKg)} kg. Meals you didn’t log make this look better than it is.'}',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
        ],
        if (t?.floored == true) ...[
          const SizedBox(height: 8),
          Text('Your chosen pace would mean eating under ${_kcal(t!.target)} kcal a day, so the target stops there. Expect about ${_num(t.realRateKg)} kg a week.', style: TextStyle(color: p.warn, fontSize: 12)),
        ],
      ]),
    );
  }
}
