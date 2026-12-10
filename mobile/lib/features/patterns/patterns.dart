// A Dart port of src/lib/calc/stats.ts and src/lib/calc/patterns.ts: compares
// days with something (a habit done, a workout, 8k steps…) against days
// without, with Welch's t-test and a false-discovery correction. Keep in step.
import 'dart:math' as math;

import '../../core/dates.dart';
import '../../data/models.dart';

// ---------------------------------------------------------------- stats

double meanOf(List<num> xs) => xs.fold<num>(0, (a, b) => a + b) / xs.length;

double variance(List<num> xs) {
  if (xs.length < 2) return 0;
  final m = meanOf(xs);
  return xs.fold<double>(0, (a, b) => a + math.pow(b - m, 2)) / (xs.length - 1);
}

double _logGamma(double x) {
  const c = [0.99999999999980993, 676.5203681218851, -1259.1392167224028, 771.32342877765313, -176.61502916214059, 12.507343278686905, -0.13857109526572012, 9.9843695780195716e-6, 1.5056327351493116e-7];
  if (x < 0.5) return math.log(math.pi / math.sin(math.pi * x)) - _logGamma(1 - x);
  x -= 1;
  var a = c[0];
  final t = x + 7.5;
  for (var i = 1; i < 9; i++) {
    a += c[i] / (x + i);
  }
  return 0.5 * math.log(2 * math.pi) + (x + 0.5) * math.log(t) - t + math.log(a);
}

double _betaCf(double a, double b, double x) {
  const tiny = 1e-30;
  var c = 1.0;
  var d = 1 - (a + b) * x / (a + 1);
  if (d.abs() < tiny) d = tiny;
  d = 1 / d;
  var h = d;
  for (var m = 1; m <= 200; m++) {
    final m2 = 2 * m;
    var aa = m * (b - m) * x / ((a + m2 - 1) * (a + m2));
    d = 1 + aa * d;
    if (d.abs() < tiny) d = tiny;
    c = 1 + aa / c;
    if (c.abs() < tiny) c = tiny;
    d = 1 / d;
    h *= d * c;
    aa = -(a + m) * (a + b + m) * x / ((a + m2) * (a + m2 + 1));
    d = 1 + aa * d;
    if (d.abs() < tiny) d = tiny;
    c = 1 + aa / c;
    if (c.abs() < tiny) c = tiny;
    d = 1 / d;
    final del = d * c;
    h *= del;
    if ((del - 1).abs() < 1e-10) break;
  }
  return h;
}

double incompleteBeta(double x, double a, double b) {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  final front = math.exp(_logGamma(a + b) - _logGamma(a) - _logGamma(b) + a * math.log(x) + b * math.log(1 - x));
  return x < (a + 1) / (a + b + 2) ? front * _betaCf(a, b, x) / a : 1 - front * _betaCf(b, a, 1 - x) / b;
}

double tTestP(double t, double df) => t.isFinite ? incompleteBeta(df / (df + t * t), df / 2, 0.5) : 0;

class Comparison {
  Comparison(this.diff, this.meanA, this.meanB, this.nA, this.nB, this.p);
  final double diff, meanA, meanB, p;
  final int nA, nB;
}

/// Welch's t-test: does group A differ from group B? Null when either side is too small.
Comparison? compareGroups(List<num> a, List<num> b, [int minEach = 5]) {
  if (a.length < minEach || b.length < minEach) return null;
  final mA = meanOf(a), mB = meanOf(b);
  final vA = variance(a) / a.length, vB = variance(b) / b.length;
  final se = math.sqrt(vA + vB);
  double p;
  if (se == 0) {
    p = mA == mB ? 1 : 0;
  } else {
    final t = (mA - mB) / se;
    final df = math.pow(vA + vB, 2) / (math.pow(vA, 2) / (a.length - 1 == 0 ? 1 : a.length - 1) + math.pow(vB, 2) / (b.length - 1 == 0 ? 1 : b.length - 1));
    p = tTestP(t, math.max(1, df.toDouble()));
  }
  return Comparison(mA - mB, mA, mB, a.length, b.length, p);
}

/// Benjamini-Hochberg adjusted p-values, in the input order.
List<double> adjustP(List<double> ps) {
  final n = ps.length;
  final order = [for (var i = 0; i < n; i++) (ps[i], i)]..sort((x, y) => x.$1.compareTo(y.$1));
  final q = List<double>.filled(n, 1);
  var min = 1.0;
  for (var k = n - 1; k >= 0; k--) {
    min = math.min(min, order[k].$1 * n / (k + 1));
    q[order[k].$2] = min;
  }
  return q;
}

// ---------------------------------------------------------------- patterns

class MetricInfo {
  const MetricInfo(this.id, this.label, this.better, this.night, this.minDiff);
  final String id, label, better;
  final bool night;
  final double minDiff;
}

const metrics = [
  MetricInfo('mood', 'Mood', 'up', false, 0.3),
  MetricInfo('energy', 'Energy', 'up', false, 0.3),
  MetricInfo('stress', 'Stress', 'down', false, 0.3),
  MetricInfo('sleep', 'Sleep', 'up', true, 15),
  MetricInfo('sleep_quality', 'Sleep quality', 'up', true, 0.3),
  MetricInfo('steps', 'Steps', 'up', false, 1000),
  MetricInfo('spend', 'Spending', 'down', false, 0),
];
MetricInfo metricInfo(String m) => metrics.firstWhere((x) => x.id == m);

/// One day's numbers. `sleep` is the night that ended this morning, in minutes.
typedef DayRow = Map<String, num?>;
typedef DayRows = Map<String, DayRow>;

int? sleepMinutes(String? bed, String? wake) {
  int? toMin(String? t) {
    if (t == null || t.length < 5) return null;
    final h = int.tryParse(t.substring(0, 2)), m = int.tryParse(t.substring(3, 5));
    if (h == null || m == null || h > 23 || m > 59) return null;
    return h * 60 + m;
  }

  final b = toMin(bed), w = toMin(wake);
  if (b == null || w == null) return null;
  final diff = w - b;
  return diff > 0 ? diff : diff + 24 * 60;
}

String formatDuration(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

DayRows buildRows(List<String> dates, List<Map<String, dynamic>> entries, List<Map<String, dynamic>> txs) {
  final byDate = {for (final e in entries) '${e['entry_date']}': e};
  final spend = <String, num>{};
  String? firstTx;
  for (final t in txs) {
    final d = '${t['occurred_on']}';
    if (firstTx == null || d.compareTo(firstTx) < 0) firstTx = d;
    if (t['type'] == 'expense') spend[d] = (spend[d] ?? 0) + (t['amount'] is num ? t['amount'] as num : num.tryParse('${t['amount']}') ?? 0);
  }
  num? n(Object? v) => v == null ? null : (v is num ? v : num.tryParse('$v'));
  num? nz(Object? v) => (n(v) ?? 0) == 0 ? null : n(v);
  return {
    for (final d in dates)
      d: {
        'mood': n(byDate[d]?['mood']),
        'energy': n(byDate[d]?['energy']),
        'stress': n(byDate[d]?['stress']),
        'sleep': byDate[d] == null ? null : sleepMinutes(byDate[d]!['bedtime'] as String?, byDate[d]!['wake_time'] as String?),
        'sleep_quality': n(byDate[d]?['sleep_quality']),
        'steps': nz(byDate[d]?['steps']),
        'water': nz(byDate[d]?['water_ml']),
        'spend': firstTx != null && d.compareTo(firstTx) >= 0 ? (spend[d] ?? 0).round() : null,
      },
  };
}

num? outcome(DayRows rows, String metric, String date) => rows[metricInfo(metric).night ? addDays(date, 1) : date]?[metric];

class Factor {
  Factor({required this.id, required this.day, required this.night, this.excludes = const [], required this.on, this.test});
  final String id, day, night;
  final List<String> excludes;
  final bool? Function(String date) on;
  final ({String title, String change})? test;
}

String _fmtInt(num n) => n.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+\d$)'), (m) => '${m[1]},');

List<Factor> buildFactors({
  required DayRows rows,
  required String today,
  required List<Habit> habits,
  required Map<String, Map<String, HabitLog>> habitLogs,
  required List<String> workouts,
  required ({num steps, num sleepMin, num waterMl}) goals,
  List<Factor> extra = const [],
}) {
  final f = <Factor>[];
  for (final h in habits) {
    final logs = habitLogs[h.id] ?? const {};
    final did = h.kind == 'quit' ? 'you kept to “${h.name}”' : 'you did “${h.name}”';
    f.add(Factor(
      id: 'habit:${h.id}',
      day: 'on days $did',
      night: 'on nights after $did',
      on: (d) {
        if (!h.isDue(d, weekdayBit(d))) return null;
        final s = logs[d]?.status;
        if (s == 'done') return true;
        if (s == 'pause' || s == 'freeze') return null;
        if (s == 'skip') return false;
        return d.compareTo(today) < 0 ? false : null;
      },
      test: (title: h.kind == 'quit' ? 'Keep to “${h.name}” every day' : 'Do “${h.name}” every day', change: h.name),
    ));
  }
  if (workouts.isNotEmpty) {
    final done = workouts.toSet();
    final first = (done.toList()..sort()).first;
    f.add(Factor(
      id: 'workout',
      day: 'on days you worked out',
      night: 'on nights after you worked out',
      on: (d) => d.compareTo(first) < 0 || d.compareTo(today) > 0 ? null : done.contains(d),
      test: (title: 'Work out every day', change: 'A workout every day'),
    ));
  }
  final steps = _fmtInt(goals.steps);
  f.add(Factor(
    id: 'steps',
    day: 'on days you walk $steps+ steps',
    night: 'on nights after you walk $steps+ steps',
    excludes: ['steps'],
    on: (d) {
      final s = rows[d]?['steps'];
      return s == null ? null : s >= goals.steps;
    },
    test: (title: 'Walk $steps steps a day', change: '$steps+ steps every day'),
  ));
  final sleepGoal = formatDuration(goals.sleepMin.round());
  f.add(Factor(
    id: 'slept',
    day: 'on days after $sleepGoal+ of sleep',
    night: '',
    excludes: ['sleep', 'sleep_quality'],
    on: (d) {
      final s = rows[d]?['sleep'];
      return s == null ? null : s >= goals.sleepMin;
    },
    test: (title: 'Sleep $sleepGoal a night', change: 'In bed early enough for $sleepGoal of sleep'),
  ));
  final water = '${(goals.waterMl / 100).round() / 10} L';
  f.add(Factor(
    id: 'water',
    day: 'on days you drink $water+ of water',
    night: 'on nights after you drink $water+ of water',
    on: (d) {
      final w = rows[d]?['water'];
      return w == null ? null : w >= goals.waterMl;
    },
    test: (title: 'Drink $water of water a day', change: '$water of water every day'),
  ));
  f.addAll(extra);
  f.add(Factor(id: 'weekend', day: 'on weekends', night: 'on Saturday and Sunday nights', on: (d) => d.compareTo(today) > 0 ? null : weekdayBit(d) == 0 || weekdayBit(d) == 6));
  return f;
}

/// A factor from a set of days (alcohol, reading, …) once it has started.
Factor? daysFactor(String id, Set<String> days, String today, String day, String night, [({String title, String change})? test]) {
  if (days.isEmpty) return null;
  final first = (days.toList()..sort()).first;
  return Factor(id: id, day: day, night: night, on: (d) => d.compareTo(first) < 0 || d.compareTo(today) > 0 ? null : days.contains(d), test: test);
}

/// Your own trackers as factors: ticks against no ticks, numbers split at your usual value.
List<Factor> trackerFactors(List<Map<String, dynamic>> trackers, List<Map<String, dynamic>> entries) {
  final out = <Factor>[];
  num? numeric(Object? v) => v is bool ? (v ? 1 : 0) : v is num ? v : null;
  for (final t in trackers) {
    final fields = ((t['fields'] as List?) ?? const []).whereType<Map>().toList();
    final byDate = {for (final e in entries.where((e) => e['tracker_id'] == t['id'])) '${e['entry_date']}': (e['data'] as Map?) ?? const {}};
    for (final fl in fields.where((x) => x['type'] != 'text')) {
      final fid = '${fl['id']}';
      final values = [for (final d in byDate.values) numeric(d[fid])].whereType<num>().toList();
      final name = fields.length > 1 ? '${t['name']} ${'${fl['label']}'.toLowerCase()}' : '${t['name']}';
      String when;
      bool? Function(String) on;
      if (fl['type'] == 'checkbox') {
        when = 'you tick “${t['name']}: ${fl['label']}”';
        on = (d) {
          final v = byDate[d]?[fid];
          return v is bool ? v : null;
        };
      } else {
        if (values.toSet().length < 3) continue;
        final distinct = values.toSet().toList()..sort();
        final sorted = [...values]..sort();
        final median = sorted[sorted.length ~/ 2];
        final cut = median > distinct.first ? median : distinct[1];
        final shown = fl['type'] == 'timer' ? '${cut.round()} min+' : '${(cut * 10).round() / 10}+';
        when = fl['type'] == 'scale' ? 'your $name is $shown out of 5' : fl['type'] == 'timer' ? 'you log $shown of $name' : 'you log $shown ${fl['unit'] ?? '${fl['label']}'.toLowerCase()} of ${t['name']}';
        on = (d) {
          final v = numeric(byDate[d]?[fid]);
          return v == null ? null : v >= cut;
        };
      }
      out.add(Factor(id: 'tracker:${t['id']}:$fid', day: 'on days $when', night: 'on nights after $when', on: on));
    }
  }
  return out;
}

Factor? spendFactor(DayRows rows, List<String> dates, String today, String Function(num) money) {
  final spent = [for (final d in dates.where((d) => d.compareTo(today) <= 0)) rows[d]?['spend']].whereType<num>().where((v) => v > 0).toList()..sort();
  if (spent.length < 5) return null;
  final i = (spent.length * 0.75).floor();
  final cut = spent[i] != 0 ? spent[i] : spent.last;
  if (cut <= 0) return null;
  final shown = '${money(cut)}+';
  return Factor(
    id: 'big-spend',
    day: 'on days you spend $shown',
    night: 'on nights after you spend $shown',
    excludes: ['spend'],
    on: (d) {
      if (d.compareTo(today) > 0) return null;
      final s = rows[d]?['spend'];
      return s == null ? null : s >= cut;
    },
    test: (title: 'Keep spending under ${money(cut)} a day', change: 'No single day over ${money(cut)}'),
  );
}

Factor stressFactor(DayRows rows, String today) => Factor(
      id: 'stressful',
      day: 'on stressful days (4+ out of 5)',
      night: 'on nights after a stressful day',
      excludes: ['stress', 'mood', 'energy'],
      on: (d) {
        if (d.compareTo(today) > 0) return null;
        final s = rows[d]?['stress'];
        return s == null ? null : s >= 4;
      },
    );

double minDiff(String metric, List<num> values) => metric == 'spend' ? math.max(1, 0.15 * (values.isEmpty ? 0 : meanOf(values))) : metricInfo(metric).minDiff;

/// "Your mood is 0.6 higher on days you worked out (3.9 vs 3.3 out of 5)."
String describePattern(String metric, String phrase, Comparison c, String Function(num) money) {
  final up = c.diff > 0;
  String mins(num n) => n.round() < 60 ? '${n.round()} min' : formatDuration(n.round());
  String one(num n) => ((n * 10).round() / 10).toStringAsFixed(1);
  String fmt(num n) => switch (metric) { 'sleep' => formatDuration(n.round()), 'steps' => _fmtInt(n), 'spend' => money(n), _ => one(n) };
  if (!RegExp(r'[1-9]').hasMatch(fmt(c.diff.abs())) || (metric == 'sleep' && c.diff.abs().round() == 0)) {
    final unit = const ['mood', 'energy', 'stress', 'sleep_quality'].contains(metric) ? ' out of 5' : metric == 'spend' ? ' a day' : '';
    return '${metricInfo(metric).label} is about the same $phrase (${fmt(c.meanA)} vs ${fmt(c.meanB)}$unit).';
  }
  return switch (metric) {
    'mood' || 'energy' || 'stress' => 'Your $metric is ${one(c.diff.abs())} ${up ? 'higher' : 'lower'} $phrase (${one(c.meanA)} vs ${one(c.meanB)} out of 5).',
    'sleep_quality' => 'Your sleep quality is ${one(c.diff.abs())} ${up ? 'higher' : 'lower'} $phrase (${one(c.meanA)} vs ${one(c.meanB)} out of 5).',
    'sleep' => 'You sleep ${mins(c.diff.abs())} ${up ? 'more' : 'less'} $phrase (${formatDuration(c.meanA.round())} vs ${formatDuration(c.meanB.round())}).',
    'steps' => 'You walk ${_fmtInt(c.diff.abs())} ${up ? 'more' : 'fewer'} steps $phrase (${_fmtInt(c.meanA)} vs ${_fmtInt(c.meanB)}).',
    _ => 'You spend ${money(c.diff.abs())} ${up ? 'more' : 'less'} $phrase (${money(c.meanA)} vs ${money(c.meanB)} a day).',
  };
}

class Finding {
  Finding({required this.id, required this.factorId, required this.metric, required this.text, required this.good, required this.strength, required this.nA, required this.nB, required this.p, required this.q, this.test});
  final String id, factorId, metric, text, strength; // strong likely hint
  final bool good;
  final int nA, nB;
  final double p, q;
  final ({String title, String change, String metric})? test;
}

const strengthLabel = {'strong': 'Strong pattern', 'likely': 'Likely pattern', 'hint': 'Early hint, could be chance'};

List<Finding> findPatterns(List<String> dates, DayRows rows, List<Factor> factors, String Function(num) money) {
  final tests = <(Factor, String, Comparison, double)>[];
  for (final f in factors) {
    final flags = [for (final d in dates) (d, f.on(d))].where((x) => x.$2 != null).toList();
    if (flags.where((x) => x.$2!).length < 5 || flags.where((x) => !x.$2!).length < 5) continue;
    for (final m in metrics) {
      if (f.excludes.contains(m.id) || (m.night && f.night.isEmpty)) continue;
      final a = <num>[], b = <num>[];
      for (final (d, v) in flags) {
        final x = outcome(rows, m.id, d);
        if (x != null) (v! ? a : b).add(x);
      }
      final c = compareGroups(a, b);
      if (c != null) tests.add((f, m.id, c, minDiff(m.id, [...a, ...b])));
    }
  }
  final qs = adjustP([for (final t in tests) t.$3.p]);
  final out = <Finding>[];
  for (var i = 0; i < tests.length; i++) {
    final (f, metric, c, min) = tests[i];
    if (c.diff.abs() < min) continue;
    final q = qs[i];
    final n = c.nA + c.nB;
    final strength = q < 0.05 && n >= 30 ? 'strong' : q < 0.1 ? 'likely' : c.p < 0.05 ? 'hint' : null;
    if (strength == null) continue;
    final info = metricInfo(metric);
    out.add(Finding(
      id: '${f.id}|$metric',
      factorId: f.id,
      metric: metric,
      text: describePattern(metric, info.night ? f.night : f.day, c, money),
      good: (c.diff > 0) == (info.better == 'up'),
      strength: strength,
      nA: c.nA,
      nB: c.nB,
      p: c.p,
      q: q,
      test: f.test == null ? null : (title: f.test!.title, change: f.test!.change, metric: metric),
    ));
  }
  const rank = {'strong': 0, 'likely': 1, 'hint': 2};
  out.sort((x, y) => rank[x.strength]! != rank[y.strength]! ? rank[x.strength]!.compareTo(rank[y.strength]!) : x.q.compareTo(y.q));
  return out;
}
