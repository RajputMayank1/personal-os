import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/experiments/experiments_calc.dart';
import 'package:selfstacker/features/patterns/patterns.dart';
import 'package:selfstacker/features/patterns/patterns_data.dart';

String money(num n) => '₹${n.round()}';
const today = '2026-11-25';
final dates = dateRange(addDays(today, -59), today);
double noise(int i) => ((i * 37) % 7) / 10 - 0.3;

void main() {
  group('stats', () {
    test('matches t-table p-values', () {
      expect(tTestP(2.228, 10), closeTo(0.05, 0.001));
      expect(tTestP(2.0, 10), closeTo(0.0734, 0.001));
      expect(tTestP(0, 5), closeTo(1, 1e-6));
    });
    test('needs 5 days on each side', () {
      expect(compareGroups([1, 2, 3, 4], [1, 2, 3, 4, 5]), isNull);
      final c = compareGroups([5, 5, 4, 5, 5, 4], [2, 3, 2, 3, 2, 3])!;
      expect(c.diff, closeTo(2.17, 0.05));
      expect(c.p, lessThan(0.001));
    });
    test('adjusts p-values for many tests', () {
      final q = adjustP([0.01, 0.04, 0.03, 0.5]);
      expect(q[0], closeTo(0.04, 1e-6));
      expect(q[1], closeTo(0.0533, 0.001));
      expect(q[3], 0.5);
    });
  });

  group('patterns', () {
    final habit = Habit(id: 'h1', name: 'Read', days: 127, startDate: dates[0]);
    final read = {for (final (i, d) in dates.indexed) if (i.isEven) d};
    final entries = [
      for (final (i, d) in dates.indexed)
        {
          'entry_date': d,
          'mood': read.contains(d) ? 4 : 3,
          'energy': 3 + (i % 3 == 0 ? 1 : 0),
          'stress': 3,
          'bedtime': read.contains(addDays(d, -1)) ? '22:30' : '23:10',
          'wake_time': '06:30',
          'steps': (6000 + noise(i) * 2000).round(),
        }
    ];
    final logs = {'h1': {for (final d in read) d: HabitLog(habitId: 'h1', date: d, status: 'done')}};
    final rows = buildRows(dates, entries, []);
    final factors = buildFactors(rows: rows, today: today, habits: [habit], habitLogs: logs, workouts: [], goals: (steps: 8000, sleepMin: 480, waterMl: 2500));
    final found = findPatterns(dates, rows, factors, money);

    test('finds the real effects in plain words', () {
      final mood = found.firstWhere((f) => f.id == 'habit:h1|mood');
      expect(mood.strength, 'strong');
      expect(mood.good, true);
      expect(mood.text, 'Your mood is 1.0 higher on days you did “Read” (4.0 vs 3.0 out of 5).');
      final sleep = found.firstWhere((f) => f.id == 'habit:h1|sleep');
      expect(sleep.text, startsWith('You sleep 40 min more on nights after you did “Read”'));
      expect(mood.test?.metric, 'mood');
    });

    test("doesn't report noise", () {
      expect(found.where((f) => f.id == 'habit:h1|stress'), isEmpty);
      expect(found.where((f) => f.id == 'habit:h1|steps'), isEmpty);
      expect(found.where((f) => f.factorId == 'weekend' && f.strength != 'hint'), isEmpty);
    });

    test('counts spending as 0 only after money logging starts', () {
      final r = buildRows(dates, [], [
        {'occurred_on': dates[10], 'amount': '120.50', 'type': 'expense'}
      ]);
      expect(r[dates[9]]!['spend'], isNull);
      expect(r[dates[10]]!['spend'], 121);
      expect(r[dates[11]]!['spend'], 0);
    });

    test("says 'about the same' instead of a zero difference", () {
      expect(describePattern('sleep', 'on nights during the experiment', Comparison(0.2, 458, 457.8, 5, 5, 1), money),
          'Sleep is about the same on nights during the experiment (7h 38m vs 7h 38m).');
      expect(describePattern('steps', 'on weekends', Comparison(1200, 7200, 6000, 5, 5, 1), money), startsWith('You walk 1,200 more steps'));
    });
  });

  group('experiments', () {
    final start = addDays(today, -13);
    Experiment exp({String? startDate, String? stopped}) => Experiment.fromRow({
          'id': 'e1',
          'title': 'No caffeine after noon',
          'metrics': ['sleep', 'mood'],
          'start_date': startDate ?? start,
          'days': 14,
          'baseline_days': 14,
          'stopped_on': stopped,
        });
    final all = dateRange(addDays(start, -14), today);
    final rows = buildRows(all, [
      for (final (i, d) in all.indexed)
        {'entry_date': d, 'mood': 3 + (i % 2), 'bedtime': d.compareTo(start) > 0 ? '22:15' : '23:00', 'wake_time': i % 3 != 0 ? '06:30' : '06:40'}
    ], []);
    final logs = {for (final (i, d) in dateRange(start, today).indexed) d: i != 3};

    test('compares kept days with the days before', () {
      final r = experimentResult(exp(), logs, rows, today, money);
      expect(r.state, 'running');
      expect(r.day, 14);
      expect(r.kept, 13);
      expect(r.missed, 1);
      expect(r.results[0].verdict, 'better');
      expect(r.results[0].text, matches(RegExp(r'^You sleep 4\d min more on nights during the experiment than before')));
      expect(r.results[1].verdict, 'same');
    });

    test("is early with too little data, and knows when it's over", () {
      expect(experimentResult(exp(startDate: addDays(today, -2)), {}, rows, today, money).results[0].verdict, 'early');
      expect(experimentState(exp(), addDays(today, 1)), 'finished');
      expect(experimentState(exp(stopped: addDays(today, -3)), today), 'stopped');
      expect(experimentState(exp(startDate: addDays(today, 1)), today), 'upcoming');
    });
  });
}
