import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../core/dates.dart';
import '../../core/prefs.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../goals/goals_screen.dart' show krProgress;
import 'dashboard_calc.dart';

/// Everything on the dashboard, read in one go.
class Dashboard {
  Dashboard({
    required this.today,
    required this.week,
    required this.entries,
    required this.goals,
    required this.readiness,
    this.trend = const [],
    this.vitals = const {},
    required this.habits,
    required this.deep,
    required this.workouts,
    required this.money,
    required this.currency,
    required this.plan,
    this.countdown,
    this.calories,
    this.protein,
    this.calorieGoal,
    this.proteinGoal,
    this.caloriesByDay = const [],
    this.usesFood = false,
    this.missing = const [],
  });

  final String today;

  /// The last seven dates, ending today.
  final List<String> week;
  final Map<String, DailyEntry> entries;
  final Goals goals;
  final Readiness readiness;

  /// Readiness for the last 14 days.
  final List<int?> trend;

  /// Heart readings by day. Empty without a Fitbit that takes them.
  final Map<String, Vitals> vitals;

  /// (done, due) for each day of [week].
  final List<(int, int)> habits;

  /// Deep-work minutes for each day of [week].
  final List<int> deep;

  /// Days of [week] with a workout, ticked or synced.
  final int workouts;
  final MonthMoney money;
  final String currency;
  final List<PlanItem> plan;
  final Countdown? countdown;
  final num? calories, protein, calorieGoal, proteinGoal;

  /// Calories for each day of [week], null when nothing was logged.
  final List<num?> caloriesByDay;

  /// Whether any meal was logged this week.
  final bool usesFood;

  /// Parts that couldn't be read, so a gap is never passed off as a zero.
  final List<String> missing;

  DailyEntry get entry => entries[today] ?? DailyEntry(today);
}

/// Heart readings since [from]. None at all until the server has a place for
/// them (its synced_vitals migration), which isn't something to report here.
Future<Map<String, Vitals>> loadVitals(String from) async {
  try {
    return Vitals.byDay(await Rows.instance.list('synced_vitals', gteColumn: 'reading_on', gteValue: from));
  } on PostgrestException catch (e) {
    if (e.code == 'PGRST205') return const {};
    rethrow;
  }
}

Future<Readiness> loadReadiness() async {
  final t = todayIso(), from = addDays(t, -baselineDays);
  final (rows, vitals) = await (Api.instance.entries(from, t), loadVitals(from)).wait;
  return Readiness.from({for (final e in rows) e.date: e}, t, vitals: vitals);
}

Future<Dashboard> loadDashboard() async {
  final api = Api.instance, rows = Rows.instance;
  final t = todayIso();
  final week = [for (var i = 6; i >= 0; i--) addDays(t, -i)];
  final missing = <String>[];
  // The page needs your days; any other part that fails is named instead of shown as zero.
  // Two extra weeks, so the readiness trend has a usual to compare with too.
  final entriesF = api.entries(addDays(t, -baselineDays - 13), t);
  Future<T?> part<T>(String name, bool on, Future<T> Function() f) async {
    if (!on) return null;
    try {
      return await f();
    } catch (_) {
      if (!missing.contains(name)) missing.add(name);
      return null;
    }
  }

  final vitalsF = part('heart readings', true, () => loadVitals(addDays(t, -baselineDays - 13)));
  final habitsOnScreen = Prefs.shows('habits'), money = Prefs.shows('money'), health = Prefs.shows('health'), food = Prefs.shows('food');
  final goalsF = part('daily goals', true, api.goals);
  final habitsF = part('habits', habitsOnScreen, api.habits);
  final logsF = part('habits', habitsOnScreen, () => api.habitLogs(week.first, t));
  final focusF = part('focus sessions', Prefs.shows('focus'), () => api.timeEntries(AppClock.instant(parseIso(week.first))));
  final txF = part('money', money, () => api.transactions(monthStart(t), addDays(t, 1)));
  final budgetsF = part('money', money, api.budgets);
  final profileF = part('money', money, api.profile);
  final topF = part('tasks', true, () => api.topTasks(t));
  final openF = part('tasks', true, api.openTasks);
  final workoutsF = part('workouts', health, () => rows.list('workout_logs', gteColumn: 'done_on', gteValue: week.first));
  final syncedF = part('workouts', health, () => rows.list('synced_workouts', gteColumn: 'done_on', gteValue: week.first));
  final mealsF = part('food', food, () => rows.list('meals', gteColumn: 'eaten_on', gteValue: week.first));
  final settingsF = part('food', food, () => rows.list('user_settings'));
  final dreamsF = part('goals', Prefs.shows('goals'), () => rows.list('goals', eq: {'status': 'active'}));
  final krsF = part('goals', Prefs.shows('goals'), () => rows.list('key_results'));
  final examsF = part('exams', Prefs.shows('study'), () => rows.list('exams', eq: {'archived': false}));

  final entries = {for (final e in await entriesF) e.date: e};
  final vitals = await vitalsF ?? const <String, Vitals>{};
  final habits = await habitsF ?? const <Habit>[];
  final status = {for (final l in await logsF ?? const <HabitLog>[]) '${l.habitId}|${l.date}': l.status};
  final focus = await focusF ?? const <TimeEntry>[];
  final deep = {for (final d in week) d: 0};
  for (final f in focus.where((f) => f.deep)) {
    final d = isoDate(f.startedAt);
    if (deep.containsKey(d)) deep[d] = deep[d]! + f.minutes;
  }
  final workoutDays = {
    for (final list in [await workoutsF, await syncedF])
      for (final w in list ?? const <Map<String, dynamic>>[])
        if ('${w['done_on']}'.compareTo(t) <= 0) '${w['done_on']}',
  };
  final meals = await mealsF ?? const <Map<String, dynamic>>[];
  num? total(String k, [String? date]) {
    final v = [for (final m in meals) if (m['eaten_on'] == (date ?? t)) ?asNumOrNull(m[k])];
    return v.isEmpty ? null : v.reduce((a, b) => a + b);
  }

  final settings = (await settingsF)?.firstOrNull;
  final krs = await krsF ?? const <Map<String, dynamic>>[];
  int daysTo(String date) => parseIso(date).difference(parseIso(t)).inDays;
  double? progress(Object? id) {
    final v = [for (final k in krs) if (k['goal_id'] == id) krProgress(k)];
    return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  }

  final countdown = nearest([
    for (final g in await dreamsF ?? const <Map<String, dynamic>>[])
      if (g['target_date'] case final String d) Countdown('${g['title']}', d, daysTo(d), progress: progress(g['id'])),
    for (final e in await examsF ?? const <Map<String, dynamic>>[])
      if (e['exam_date'] case final String d) Countdown('${e['name']}', d, daysTo(d), exam: true),
  ]);

  return Dashboard(
    today: t,
    week: week,
    entries: entries,
    goals: await goalsF ?? const Goals(),
    readiness: Readiness.from(entries, t, vitals: vitals),
    trend: readinessTrend(entries, t, vitals: vitals),
    vitals: vitals,
    habits: [for (final d in week) habitsOn(d, habits, status)],
    deep: deep.values.toList(),
    workouts: workoutDays.length,
    money: MonthMoney.from(await txF ?? const [], t, (await budgetsF)?.where((b) => b.category == null).firstOrNull?.limit),
    currency: (await profileF)?.currency ?? 'INR',
    plan: planFor(today: t, entry: entries[t] ?? DailyEntry(t), tasks: [...await topF ?? const [], ...await openF ?? const []], focus: focus),
    countdown: countdown,
    calories: total('calories'),
    protein: total('protein_g'),
    calorieGoal: asNumOrNull(settings?['calorie_goal']),
    proteinGoal: asNumOrNull(settings?['protein_goal_g']),
    caloriesByDay: [for (final d in week) total('calories', d)],
    usesFood: meals.isNotEmpty,
    missing: missing,
  );
}
