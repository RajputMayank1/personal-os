import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import 'patterns.dart';

const patternDays = 90;
const patternMinDays = 14;

bool hasCheckinRow(Map<String, dynamic>? r) =>
    r != null &&
    const ['mood', 'energy', 'stress', 'sleep_quality', 'bedtime', 'wake_time', 'top_focus', 'went_well', 'could_improve', 'grateful_for', 'note']
        .any((k) => r[k] != null && r[k] != '');

/// The 90 days of numbers patterns are found in, and what was found.
class PatternContext {
  PatternContext({required this.findings, required this.checkins, required this.dates, required this.rows, required this.money});
  final List<Finding> findings;
  final int checkins;
  final List<String> dates;
  final DayRows rows;
  final String Function(num) money;
}

List<String> dateRange(String from, String to) => [for (var d = from; d.compareTo(to) <= 0; d = addDays(d, 1)) d];

/// Daily numbers from [from] to [to], plus the day after for that night's sleep.
Future<({DayRows rows, int checkins})> loadRows(String from, String to) async {
  final r = await Future.wait([
    Rows.instance.list('daily_entries', gteColumn: 'entry_date', gteValue: from),
    Rows.instance.list('transactions', eq: {'deleted_at': null}, gteColumn: 'occurred_on', gteValue: from),
  ]);
  final next = addDays(to, 1);
  final entries = r[0].where((e) => '${e['entry_date']}'.compareTo(next) <= 0).toList();
  final txs = r[1].where((t) => '${t['occurred_on']}'.compareTo(to) <= 0).toList();
  return (
    rows: buildRows(dateRange(from, next), entries, txs),
    checkins: entries.where((e) => '${e['entry_date']}'.compareTo(to) <= 0 && hasCheckinRow(e)).length,
  );
}

List<Factor> drinkFactors(List<Map<String, dynamic>> drinks, String today, String? cutoff) {
  final out = <Factor>[];
  final alcohol = {for (final d in drinks.where((d) => d['kind'] == 'alcohol')) '${d['drunk_on']}'};
  final a = daysFactor('alcohol', alcohol, today, 'on days you drink alcohol', 'on nights after you drink alcohol', (title: 'No alcohol for 2 weeks', change: 'No alcohol'));
  if (a != null) out.add(a);
  final caffeine = drinks.where((d) => d['kind'] == 'caffeine').toList();
  if (cutoff != null && caffeine.isNotEmpty) {
    final cut = cutoff.length >= 5 ? cutoff.substring(0, 5) : cutoff;
    final late = {
      for (final d in caffeine)
        if (d['drunk_at'] != null && '${d['drunk_at']}'.padRight(5).substring(0, 5).compareTo(cut) >= 0) '${d['drunk_on']}'
    };
    final first = ([for (final d in caffeine) '${d['drunk_on']}']..sort()).first;
    if (late.isNotEmpty) {
      out.add(Factor(
        id: 'late-caffeine',
        day: 'on days you have caffeine after $cut',
        night: 'on nights after caffeine past $cut',
        on: (d) => d.compareTo(first) < 0 || d.compareTo(today) > 0 ? null : late.contains(d),
        test: (title: 'No caffeine after $cut', change: 'No coffee, tea or cola after $cut'),
      ));
    }
  }
  return out;
}

String _mins(int m) => m < 60 ? '$m min' : formatDuration(m);

Factor? deepWorkFactor(List<TimeEntry> entries, String today, int goalMin) {
  final done = entries.where((e) => e.endedAt != null).toList();
  if (done.isEmpty || goalMin <= 0) return null;
  final deep = <String, int>{};
  String? first;
  for (final e in done) {
    final d = isoDate(e.startedAt);
    if (first == null || d.compareTo(first) < 0) first = d;
    if (e.deep) deep[d] = (deep[d] ?? 0) + e.minutes;
  }
  final goal = _mins(goalMin);
  return Factor(
    id: 'deep-work',
    day: 'on days with $goal+ of deep work',
    night: 'on nights after $goal+ of deep work',
    on: (d) => d.compareTo(first!) < 0 || d.compareTo(today) > 0 ? null : (deep[d] ?? 0) >= goalMin,
    test: (title: '$goal of deep work a day', change: '$goal of focused, distraction-free work every day'),
  );
}

/// Patterns across everything you track, over the last 90 days.
Future<PatternContext> loadPatterns() async {
  final today = todayIso();
  final from = addDays(today, -(patternDays - 1));
  final dates = dateRange(from, today);
  final api = Api.instance;
  final r = await Future.wait<Object?>([
    api.goals(),
    api.habits(),
    api.habitLogs(from, today),
    Rows.instance.list('workout_logs', gteColumn: 'done_on', gteValue: from),
    loadRows(from, today),
    Rows.instance.list('trackers'),
    Rows.instance.list('tracker_entries', gteColumn: 'entry_date', gteValue: from),
    Rows.instance.list('user_settings', limit: 1),
    Rows.instance.list('drinks', gteColumn: 'drunk_on', gteValue: from),
    api.timeEntries(AppClock.instant(parseIso(from))),
    Rows.instance.list('reading_logs', gteColumn: 'log_date', gteValue: from),
    api.profile(),
  ].map((f) => f.then<Object?>((v) => v, onError: (_) => null)));
  final goals = (r[0] as Goals?) ?? const Goals();
  final habits = (r[1] as List<Habit>?) ?? const <Habit>[];
  final logs = <String, Map<String, HabitLog>>{};
  for (final l in (r[2] as List<HabitLog>?) ?? const <HabitLog>[]) {
    (logs[l.habitId] ??= {})[l.date] = l;
  }
  final workouts = [for (final w in (r[3] as List<Map<String, dynamic>>?) ?? const <Map<String, dynamic>>[]) '${w['done_on']}'];
  final base = (r[4] as ({DayRows rows, int checkins})?) ?? (rows: <String, DayRow>{}, checkins: 0);
  final rows = base.rows;
  final settings = ((r[7] as List<Map<String, dynamic>>?) ?? const []).firstOrNull;
  final cutoff = settings == null ? '14:00' : (settings['caffeine_cutoff'] as String?);
  final deepGoal = (settings?['deep_work_goal_min'] as num?)?.toInt() ?? 120;
  final reading = {for (final l in (r[10] as List<Map<String, dynamic>>?) ?? const <Map<String, dynamic>>[]) '${l['log_date']}'}..removeWhere((d) => d.compareTo(today) > 0);
  final currency = (r[11] as Profile?)?.currency ?? 'INR';
  String money(num n) => formatMoney(n.round(), currency);
  final deep = deepWorkFactor((r[9] as List<TimeEntry>?) ?? const [], today, deepGoal);
  final read = daysFactor('reading', reading, today, 'on days you read', 'on nights after you read', (title: 'Read every day', change: 'Read at least 10 pages a day'));
  final big = spendFactor(rows, dates, today, money);
  final trackers = ((r[5] as List<Map<String, dynamic>>?) ?? const <Map<String, dynamic>>[]);
  final trackerEntries = ((r[6] as List<Map<String, dynamic>>?) ?? const <Map<String, dynamic>>[]);
  final factors = buildFactors(
    rows: rows,
    today: today,
    habits: habits,
    habitLogs: logs,
    workouts: workouts,
    goals: (steps: goals.steps, sleepMin: goals.sleepMin, waterMl: goals.waterMl),
    extra: [
      ...trackerFactors(trackers, trackerEntries),
      ...drinkFactors((r[8] as List<Map<String, dynamic>>?) ?? const [], today, cutoff),
      ?deep,
      ?read,
      ?big,
      stressFactor(rows, today),
    ],
  );
  return PatternContext(findings: findPatterns(dates, rows, factors, money), checkins: base.checkins, dates: dates, rows: rows, money: money);
}
