import '../../core/dates.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import 'coach_calc.dart';

/// Life score for the last [weeks] weeks (oldest first, last = the 7 days to
/// today), and your goals. Shared by Coach and the score on Today.
Future<(List<WeekScore>, Goals)> loadWeekScores({int weeks = 5}) async {
  final t = todayIso();
  final from = addDays(t, -7 * weeks + 1);
  final api = Api.instance;
  final r = await Future.wait([
    api.entries(from, t),
    api.goals(),
    api.habits(),
    api.habitLogs(from, t),
    api.timeEntries(DateTime(parseIso(from).year, parseIso(from).month, parseIso(from).day)),
    api.transactions(from, addDays(t, 1)), // the end date is not included
    api.budgets(),
  ]);
  final goals = r[1] as Goals;
  final entries = {for (final e in r[0] as List<DailyEntry>) e.date: e};
  final done = {for (final l in r[3] as List<HabitLog>) if (l.status == 'done') '${l.habitId}|${l.date}'};
  final deep = <String, int>{};
  for (final te in r[4] as List<TimeEntry>) {
    if (!te.deep) continue;
    final d = isoDate(DateTime.utc(te.startedAt.year, te.startedAt.month, te.startedAt.day));
    deep[d] = (deep[d] ?? 0) + te.minutes;
  }
  final spend = <String, num>{};
  for (final x in r[5] as List<Txn>) {
    if (x.type == 'expense') spend[x.date] = (spend[x.date] ?? 0) + x.amount;
  }
  final budget = (r[6] as List<Budget>).where((b) => b.category == null).firstOrNull?.limit;
  return (
    [
      for (var i = weeks - 1; i >= 0; i--)
        weekScore(
          start: addDays(t, -6 - 7 * i),
          end: addDays(t, -7 * i),
          entries: entries,
          goals: goals,
          habits: r[2] as List<Habit>,
          doneLogs: done,
          deepByDay: deep,
          spendByDay: spend,
          monthlyBudget: budget,
        ),
    ],
    goals,
  );
}
