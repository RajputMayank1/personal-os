// A Dart port of src/lib/calc/weight-goal.ts. Keep the two in step.
import 'dart:math' as math;

import '../../core/dates.dart';

int _daysBetween(String a, String b) => parseIso(b).difference(parseIso(a)).inDays;
double _r1(num n) => (n * 10).round() / 10;
num _round(num n, num to) => (n / to).round() * to;

const goalKinds = [('lose', 'Lose weight', '⬇️'), ('maintain', 'Stay where I am', '⚖️'), ('gain', 'Gain weight', '⬆️')];

const activityLevels = [
  ('sedentary', 'Mostly sitting', 'Desk job, little exercise', 1.2),
  ('light', 'Lightly active', 'Walks, exercise 1-3 days a week', 1.375),
  ('moderate', 'Active', 'Exercise 3-5 days a week', 1.55),
  ('active', 'Very active', 'Hard exercise 6-7 days a week', 1.725),
  ('very_active', 'Athlete or physical job', 'Training twice a day or manual work', 1.9),
];

const paces = {
  'lose': [(0.25, 'Gentle · 0.25 kg a week'), (0.5, 'Steady · 0.5 kg a week'), (0.75, 'Faster · 0.75 kg a week'), (1.0, 'Aggressive · 1 kg a week')],
  'gain': [(0.25, 'Lean · 0.25 kg a week'), (0.5, 'Faster · 0.5 kg a week')],
};

const kcalPerKg = 7700;

class WeightGoal {
  const WeightGoal({required this.kind, this.targetKg, this.startKg, this.startDate, this.rateKg = 0.5, this.heightCm, this.birthYear, this.sex, this.activity});
  final String kind;
  final num? targetKg, startKg, heightCm, birthYear;
  final String? startDate, sex, activity;
  final num rateKg;

  static num? _n(Object? v) => v == null || v == '' ? null : (v is num ? v : num.tryParse('$v'));

  /// From user_settings; [WeightGoal.kind] defaults to lose for the form.
  factory WeightGoal.fromSettings(Map<String, dynamic> s) => WeightGoal(
        kind: (s['weight_goal_kind'] as String?) ?? 'lose',
        targetKg: _n(s['weight_goal_kg']),
        startKg: _n(s['weight_goal_start_kg']),
        startDate: s['weight_goal_start_date'] as String?,
        rateKg: _n(s['weight_goal_rate_kg']) ?? 0.5,
        heightCm: _n(s['height_cm']),
        birthYear: _n(s['birth_year']),
        sex: s['sex'] as String?,
        activity: s['activity_level'] as String?,
      );
}

num bmr(num weightKg, num heightCm, num age, String sex) => 10 * weightKg + 6.25 * heightCm - 5 * age + (sex == 'male' ? 5 : -161);

num? maintenanceCalories(WeightGoal g, num? weightKg, String today) {
  if (weightKg == null || weightKg == 0 || g.heightCm == null || g.birthYear == null || g.sex == null || g.activity == null) return null;
  final factor = activityLevels.where((a) => a.$1 == g.activity).firstOrNull?.$4 ?? 1.2;
  final age = int.parse(today.substring(0, 4)) - g.birthYear!;
  return _round(bmr(weightKg, g.heightCm!, age, g.sex!) * factor, 10);
}

int calorieFloor(String? sex) => sex == 'male' ? 1500 : 1200;

class CalorieTarget {
  CalorieTarget(this.maintenance, this.target, this.delta, this.floored, this.realRateKg);
  final num maintenance, target, delta, realRateKg;
  final bool floored;
}

CalorieTarget? calorieTarget(WeightGoal g, num? weightKg, String today) {
  final maintenance = maintenanceCalories(g, weightKg, today);
  if (maintenance == null) return null;
  final perDay = g.rateKg * kcalPerKg / 7;
  num target = g.kind == 'lose' ? maintenance - perDay : g.kind == 'gain' ? maintenance + perDay : maintenance;
  target = _round(target, 50);
  final floor = calorieFloor(g.sex);
  final floored = g.kind == 'lose' && target < floor;
  if (floored) target = floor;
  final delta = target - maintenance;
  return CalorieTarget(maintenance, target, delta, floored, ((delta * 7 / kcalPerKg).abs() * 100).round() / 100);
}

({double value, String band}) bmi(num weightKg, num heightCm) {
  final v = _r1(weightKg / math.pow(heightCm / 100, 2));
  return (value: v, band: v < 18.5 ? 'underweight' : v < 23 ? 'healthy' : v < 25 ? 'overweight' : 'obese');
}

int? weeksToTarget(num fromKg, num targetKg, num rateKg) => rateKg == 0 ? null : ((targetKg - fromKg).abs() / rateKg).ceil();

typedef WeighIn = ({String date, num kg});

double? weeklyTrend(List<WeighIn> w) {
  if (w.length < 2) return null;
  final t0 = w.first.date;
  final xs = [for (final x in w) _daysBetween(t0, x.date)];
  if (xs.last - xs.first < 6) return null;
  final n = xs.length;
  final mx = xs.reduce((a, b) => a + b) / n;
  final my = w.fold<num>(0, (a, x) => a + x.kg) / n;
  num num0 = 0, den = 0;
  for (var i = 0; i < n; i++) {
    num0 += (xs[i] - mx) * (w[i].kg - my);
    den += math.pow(xs[i] - mx, 2);
  }
  return den == 0 ? null : (num0 / den * 7 * 100).round() / 100;
}

class GoalProgress {
  GoalProgress({required this.startKg, required this.currentKg, this.targetKg, required this.changeKg, this.toGoKg, required this.pct, this.expectedKg, required this.status, this.trendKg, this.etaDate, this.planDate, required this.lastWeighIn});
  final num startKg, currentKg, changeKg;
  final num? targetKg, toGoKg, expectedKg, trendKg;
  final int pct;
  final String status; // reached ahead on_track behind wrong_way steady drifting starting
  final String? etaDate, planDate;
  final String lastWeighIn;
}

GoalProgress? goalProgress(WeightGoal g, List<WeighIn> weighIns, String today) {
  final since = g.startDate != null ? weighIns.where((w) => w.date.compareTo(g.startDate!) >= 0).toList() : weighIns;
  final startKg = g.startKg ?? (since.isEmpty ? null : since.first.kg);
  if (startKg == null || since.isEmpty) return null;
  final last = since.last;
  final recentAll = since.where((w) => w.date.compareTo(addDays(last.date, -7)) > 0).toList();
  final recent = recentAll.length > 3 ? recentAll.sublist(recentAll.length - 3) : recentAll;
  final currentKg = _r1(recent.fold<num>(0, (a, w) => a + w.kg) / recent.length);
  final changeKg = _r1(currentKg - startKg);
  final startDate = g.startDate ?? since.first.date;
  final weeks = math.max(0, _daysBetween(startDate, today)) / 7;
  final trendKg = weeklyTrend(since.where((w) => w.date.compareTo(addDays(today, -28)) > 0).toList());

  if (g.kind == 'maintain' || g.targetKg == null) {
    final anchor = g.targetKg ?? startKg;
    final off = (currentKg - anchor).abs();
    return GoalProgress(
      startKg: startKg,
      currentKg: currentKg,
      targetKg: g.targetKg,
      changeKg: changeKg,
      pct: off <= 1 ? 100 : math.max(0, (100 - (off - 1) * 25).round()),
      status: since.length < 2 ? 'starting' : off <= 1 ? 'steady' : 'drifting',
      trendKg: trendKg,
      lastWeighIn: last.date,
    );
  }

  final dir = g.kind == 'lose' ? -1 : 1;
  final total = (g.targetKg! - startKg).abs();
  final moved = (currentKg - startKg) * dir;
  final toGoKg = _r1(math.max(0, (g.targetKg! - currentKg) * dir));
  final pct = total == 0 ? 100 : (moved / total * 100).round().clamp(0, 100);
  final expectedMove = math.min(total, g.rateKg * weeks);
  final expectedKg = _r1(startKg + dir * expectedMove);
  final planWeeks = weeksToTarget(startKg, g.targetKg!, g.rateKg);
  final planDate = planWeeks != null ? addDays(startDate, planWeeks * 7) : null;

  final String status;
  if (toGoKg == 0) {
    status = 'reached';
  } else if (since.length < 2 || weeks < 1) {
    status = 'starting';
  } else if (moved < -0.5) {
    status = 'wrong_way';
  } else if (moved >= expectedMove + 0.5) {
    status = 'ahead';
  } else if (moved >= expectedMove - 0.5) {
    status = 'on_track';
  } else {
    status = 'behind';
  }

  String? eta;
  if (toGoKg > 0 && trendKg != null && trendKg * dir > 0.05) {
    final days = (toGoKg / trendKg.abs() * 7).ceil();
    if (days <= 3 * 365) eta = addDays(today, days);
  }
  return GoalProgress(startKg: startKg, currentKg: currentKg, targetKg: g.targetKg, changeKg: changeKg, toGoKg: toGoKg, pct: pct, expectedKg: expectedKg, status: status, trendKg: trendKg, etaDate: eta, planDate: planDate, lastWeighIn: last.date);
}

({int days, int? avg, int onTarget, double? impliedKg}) intakeSummary(List<({String date, num? calories})> days, String kind, num? target, num? maintenance) {
  final logged = days.where((d) => d.calories != null && d.calories! > 0).toList();
  if (logged.isEmpty) return (days: 0, avg: null, onTarget: 0, impliedKg: null);
  final avg = (logged.fold<num>(0, (a, d) => a + d.calories!) / logged.length).round();
  final onTarget = target == null || target == 0
      ? 0
      : logged.where((d) => kind == 'lose' ? d.calories! <= target * 1.05 : kind == 'gain' ? d.calories! >= target * 0.95 : (d.calories! - target).abs() <= target * 0.1).length;
  final implied = maintenance == null || maintenance == 0 ? null : ((avg - maintenance) * 7 / kcalPerKg * 100).round() / 100;
  return (days: logged.length, avg: avg, onTarget: onTarget, impliedKg: implied);
}

String progressLine(WeightGoal g, GoalProgress p) {
  String kg(num n) {
    final v = _r1(n).abs();
    return '${v == v.roundToDouble() ? v.toInt() : v} kg';
  }

  String n(num? v) => v == null ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');
  final anchor = p.targetKg ?? p.startKg;
  return switch (p.status) {
    'reached' => 'You’ve reached ${n(p.targetKg)} kg. Switch the goal to “Stay where I am” to keep it there.',
    'starting' => 'Weigh in once or twice a week, same time of day, and progress will show here.',
    'steady' => 'Holding steady within 1 kg of ${n(anchor)} kg.',
    'drifting' => '${kg(p.currentKg - anchor)} ${p.currentKg > anchor ? 'above' : 'below'} where you want to stay.',
    'wrong_way' => 'Moving the wrong way: ${kg(p.changeKg)} ${p.changeKg > 0 ? 'up' : 'down'} since you started.',
    'ahead' => 'Ahead of plan: ${kg(p.changeKg)} ${g.kind == 'lose' ? 'lost' : 'gained'}, ${kg(p.toGoKg ?? 0)} to go.',
    'on_track' => 'On track: ${kg(p.changeKg)} ${g.kind == 'lose' ? 'lost' : 'gained'}, ${kg(p.toGoKg ?? 0)} to go.',
    _ => 'A little behind plan (expected ${n(p.expectedKg)} kg by now). ${kg(p.toGoKg ?? 0)} to go.',
  };
}
