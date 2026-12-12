// Cross-life insights: links between different parts of your life, such as
// "you spend 40% more on days after under 6 hours of sleep" or "your mood is
// lower after 3+ days without a workout". Everything is worked out on the
// phone from your own rows, with the same statistics as Patterns (Welch's
// t-test and a false-discovery correction); nothing is sent anywhere.
import 'dart:math' as math;

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../patterns/patterns.dart';
import '../patterns/patterns_data.dart';

/// The parts of life a link can join.
const lifeAreas = {
  'sleep': (emoji: '😴', label: 'Sleep'),
  'mind': (emoji: '🧠', label: 'Mind'),
  'money': (emoji: '💸', label: 'Money'),
  'body': (emoji: '👟', label: 'Steps'),
  'habits': (emoji: '✅', label: 'Habits'),
  'fitness': (emoji: '🏋️', label: 'Workouts'),
};

/// Which part of life each outcome belongs to.
const metricArea = {
  'mood': 'mind',
  'energy': 'mind',
  'stress': 'mind',
  'sleep': 'sleep',
  'sleep_quality': 'sleep',
  'steps': 'body',
  'spend': 'money',
};

/// Hours of sleep under which a night counts as short.
const shortSleepMin = 6 * 60;

/// Days in a row without a workout that count as a gap.
const workoutGapDays = 3;

class LifeFactor {
  LifeFactor(this.area, this.factor);
  final String area;
  final Factor factor;
}

/// One link between two parts of life.
class LifeLink {
  LifeLink({
    required this.id,
    required this.from,
    required this.to,
    required this.metric,
    required this.text,
    required this.good,
    required this.strength,
    required this.nA,
    required this.nB,
    required this.q,
    required this.size,
  });
  final String id, from, to, metric, text, strength; // strength: strong likely hint
  final bool good;
  final int nA, nB;
  final double q;

  /// How big the difference is (Cohen's d), for ranking.
  final double size;

  bool get sure => strength != 'hint';
}

/// Days after under 6 hours of sleep. Sleep on a date is the night that ended that morning.
LifeFactor shortSleepFactor(DayRows rows, String today) => LifeFactor(
      'sleep',
      Factor(
        id: 'short-sleep',
        day: 'on days after under ${formatDuration(shortSleepMin)} of sleep',
        night: '',
        on: (d) {
          if (d.compareTo(today) > 0) return null;
          final s = rows[d]?['sleep'];
          return s == null ? null : s < shortSleepMin;
        },
      ),
    );

LifeFactor lowMoodFactor(DayRows rows, String today) => LifeFactor(
      'mind',
      Factor(
        id: 'low-mood',
        day: 'on low-mood days (2 or less out of 5)',
        night: 'on nights after a low-mood day',
        on: (d) {
          if (d.compareTo(today) > 0) return null;
          final m = rows[d]?['mood'];
          return m == null ? null : m <= 2;
        },
      ),
    );

/// The day after [workoutGapDays] or more days in a row without a workout,
/// against days with a workout in the [workoutGapDays] before.
LifeFactor? workoutGapFactor(Set<String> workouts, String today) {
  if (workouts.isEmpty) return null;
  final first = (workouts.toList()..sort()).first;
  final start = addDays(first, workoutGapDays);
  return LifeFactor(
    'fitness',
    Factor(
      id: 'workout-gap',
      day: 'after $workoutGapDays+ days without a workout',
      night: '',
      on: (d) {
        if (d.compareTo(start) < 0 || d.compareTo(today) > 0) return null;
        for (var i = 1; i <= workoutGapDays; i++) {
          if (workouts.contains(addDays(d, -i))) return false;
        }
        return true;
      },
    ),
  );
}

/// Days you do at least 80% of the habits due, against days you do less.
/// Days without a due habit, paused days and today (not over yet, unless all
/// are already done) don't count.
LifeFactor? habitDayFactor(List<Habit> habits, Map<String, Map<String, HabitLog>> logs, String today) {
  final daily = habits.where((h) => h.perWeek == null).toList();
  if (daily.isEmpty) return null;
  return LifeFactor(
    'habits',
    Factor(
      id: 'habit-day',
      day: 'on days you do most of your habits',
      night: 'on nights after you do most of your habits',
      on: (d) {
        if (d.compareTo(today) > 0) return null;
        var due = 0, done = 0;
        for (final h in daily) {
          if (h.startDate.compareTo(d) > 0 || !h.isDue(d, weekdayBit(d))) continue;
          final s = logs[h.id]?[d]?.status;
          if (s == 'pause' || s == 'freeze') continue;
          due++;
          if (s == 'done') done++;
        }
        if (due == 0) return null;
        final most = done / due >= 0.8;
        if (d == today && !most) return null;
        return most;
      },
    ),
  );
}

LifeFactor stepsFactor(DayRows rows, num goal) {
  final steps = goal.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  return LifeFactor(
    'body',
    Factor(
      id: 'steps',
      day: 'on days you walk $steps+ steps',
      night: 'on nights after you walk $steps+ steps',
      on: (d) {
        final s = rows[d]?['steps'];
        return s == null ? null : s >= goal;
      },
    ),
  );
}

/// Every factor that can link two parts of life.
List<LifeFactor> lifeFactors({
  required DayRows rows,
  required List<String> dates,
  required String today,
  required List<Habit> habits,
  required Map<String, Map<String, HabitLog>> habitLogs,
  required Set<String> workouts,
  required num stepsGoal,
  required String Function(num) money,
}) {
  final big = spendFactor(rows, dates, today, money);
  return [
    shortSleepFactor(rows, today),
    lowMoodFactor(rows, today),
    LifeFactor('mind', stressFactor(rows, today)),
    ?workoutGapFactor(workouts, today),
    ?habitDayFactor(habits, habitLogs, today),
    stepsFactor(rows, stepsGoal),
    if (big != null) LifeFactor('money', big),
  ];
}

String _pct(num a, num b) => '${((a - b).abs() / b * 100).round()}%';

String _int(num n) => n.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// "You spend 40% more on days after under 6h of sleep (₹820 vs ₹585 a day)."
String describeLink(String metric, String phrase, Comparison c, String Function(num) money) {
  final up = c.diff > 0;
  if (metric == 'spend' && c.meanB > 0) {
    return 'You spend ${_pct(c.meanA, c.meanB)} ${up ? 'more' : 'less'} $phrase (${money(c.meanA)} vs ${money(c.meanB)} a day).';
  }
  if (metric == 'steps' && c.meanB > 0) {
    return 'You walk ${_pct(c.meanA, c.meanB)} ${up ? 'more' : 'fewer'} steps $phrase (${_int(c.meanA)} vs ${_int(c.meanB)}).';
  }
  return describePattern(metric, phrase, c, money);
}

/// Links between different parts of life, surest and biggest first.
List<LifeLink> findLifeLinks(List<String> dates, DayRows rows, List<LifeFactor> factors, String Function(num) money) {
  final tests = <(LifeFactor, MetricInfo, Comparison, double, double)>[];
  for (final lf in factors) {
    final f = lf.factor;
    final flags = [for (final d in dates) (d, f.on(d))].where((x) => x.$2 != null).toList();
    if (flags.where((x) => x.$2!).length < 5 || flags.where((x) => !x.$2!).length < 5) continue;
    for (final m in metrics) {
      if (metricArea[m.id] == lf.area || f.excludes.contains(m.id) || (m.night && f.night.isEmpty)) continue;
      final a = <num>[], b = <num>[];
      for (final (d, v) in flags) {
        final x = outcome(rows, m.id, d);
        if (x != null) (v! ? a : b).add(x);
      }
      final c = compareGroups(a, b);
      if (c == null) continue;
      final sd = math.sqrt((variance(a) + variance(b)) / 2);
      tests.add((lf, m, c, minDiff(m.id, [...a, ...b]), sd > 0 ? c.diff.abs() / sd : double.infinity));
    }
  }
  final qs = adjustP([for (final t in tests) t.$3.p]);
  final out = <LifeLink>[];
  for (var i = 0; i < tests.length; i++) {
    final (lf, m, c, min, size) = tests[i];
    if (c.diff.abs() < min) continue;
    final q = qs[i];
    final strength = q < 0.05 && c.nA + c.nB >= 30 ? 'strong' : q < 0.1 ? 'likely' : c.p < 0.05 ? 'hint' : null;
    if (strength == null) continue;
    final f = lf.factor;
    out.add(LifeLink(
      id: '${f.id}|${m.id}',
      from: lf.area,
      to: metricArea[m.id]!,
      metric: m.id,
      text: describeLink(m.id, m.night ? f.night : f.day, c, money),
      good: (c.diff > 0) == (m.better == 'up'),
      strength: strength,
      nA: c.nA,
      nB: c.nB,
      q: q,
      size: size,
    ));
  }
  const rank = {'strong': 0, 'likely': 1, 'hint': 2};
  out.sort((x, y) => rank[x.strength]! != rank[y.strength]! ? rank[x.strength]!.compareTo(rank[y.strength]!) : y.size.compareTo(x.size));
  return out;
}

/// At most [perPair] links for each pair of areas, so one pair can't fill the list.
List<LifeLink> varied(List<LifeLink> links, {int perPair = 2}) {
  final seen = <String, int>{};
  return [
    for (final l in links)
      if ((seen['${l.from}>${l.to}'] = (seen['${l.from}>${l.to}'] ?? 0) + 1) <= perPair) l,
  ];
}

class LifeLinks {
  LifeLinks({required this.links, required this.checkins});
  final List<LifeLink> links;
  final int checkins;

  bool get enoughDays => checkins >= patternMinDays;
  LifeLink? get top => enoughDays ? links.where((l) => l.sure).firstOrNull : null;
}

({String day, Future<LifeLinks> links})? _cache;

/// Forgets the links worked out today, after something new was logged.
void clearLifeLinks() => _cache = null;

/// Links across the last 90 days. Kept for the day; [clearLifeLinks] forgets them.
Future<LifeLinks> loadLifeLinks() {
  final today = todayIso();
  final c = _cache;
  if (c != null && c.day == today) return c.links;
  final f = _load(today);
  _cache = (day: today, links: f);
  f.catchError((Object _) {
    if (identical(_cache?.links, f)) _cache = null;
    return LifeLinks(links: const [], checkins: 0);
  });
  return f;
}

Future<LifeLinks> _load(String today) async {
  final from = addDays(today, -(patternDays - 1));
  final dates = dateRange(from, today);
  final api = Api.instance;
  final r = await Future.wait<Object?>([
    api.goals(),
    api.habits(),
    api.habitLogs(from, today),
    Rows.instance.list('workout_logs', gteColumn: 'done_on', gteValue: from),
    Rows.instance.list('synced_workouts', gteColumn: 'done_on', gteValue: from),
    loadRows(from, today),
    api.profile(),
  ].map((f) => f.then<Object?>((v) => v, onError: (_) => null)));
  final base = r[5] as ({DayRows rows, int checkins})?;
  if (base == null) throw Exception("Couldn't load your days");
  final goals = (r[0] as Goals?) ?? const Goals();
  final logs = <String, Map<String, HabitLog>>{};
  for (final l in (r[2] as List<HabitLog>?) ?? const <HabitLog>[]) {
    (logs[l.habitId] ??= {})[l.date] = l;
  }
  final workouts = {
    for (final t in [r[3], r[4]])
      for (final w in (t as List<Map<String, dynamic>>?) ?? const <Map<String, dynamic>>[]) '${w['done_on']}',
  }..removeWhere((d) => d.compareTo(today) > 0);
  final currency = (r[6] as Profile?)?.currency ?? 'INR';
  String money(num n) => formatMoney(n.round(), currency);
  final factors = lifeFactors(
    rows: base.rows,
    dates: dates,
    today: today,
    habits: (r[1] as List<Habit>?) ?? const [],
    habitLogs: logs,
    workouts: workouts,
    stepsGoal: goals.steps,
    money: money,
  );
  return LifeLinks(links: varied(findLifeLinks(dates, base.rows, factors, money)), checkins: base.checkins);
}
