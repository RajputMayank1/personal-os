import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/checkin/quick_checkin.dart';
import 'package:selfstacker/features/insights/cross_life.dart';
import 'package:selfstacker/features/patterns/patterns.dart';
import 'package:selfstacker/features/patterns/patterns_data.dart';

String money(num n) => '₹${n.round()}';
const today = '2026-12-10';
final dates = dateRange(addDays(today, -59), today);
int wobble(int i) => (i * 37) % 7 - 3;

void main() {
  // Short nights every third day, with more spending and a lower mood the day after.
  final short = {for (final (i, d) in dates.indexed) if (i % 3 == 0) d};
  final entries = [
    for (final (i, d) in dates.indexed)
      {
        'entry_date': d,
        'mood': short.contains(d) ? 3 : 4,
        'energy': 3 + (i % 2),
        'stress': 3,
        'bedtime': short.contains(d) ? '01:30' : '23:00',
        'wake_time': '06:45',
      }
  ];
  final txs = [
    for (final (i, d) in dates.indexed) {'occurred_on': d, 'type': 'expense', 'amount': (short.contains(d) ? 700 : 500) + wobble(i) * 10},
  ];
  final rows = buildRows(dates, entries, txs);

  group('cross-life links', () {
    final factors = lifeFactors(rows: rows, dates: dates, today: today, habits: const [], habitLogs: const {}, workouts: const {}, stepsGoal: 8000, money: money);
    final links = findLifeLinks(dates, rows, factors, money);

    test('finds sleep → money in percent', () {
      final l = links.firstWhere((l) => l.id == 'short-sleep|spend');
      expect(l.from, 'sleep');
      expect(l.to, 'money');
      expect(l.strength, 'strong');
      expect(l.good, false);
      expect(l.text, matches(RegExp(r'^You spend 4\d% more on days after under 6h of sleep \(₹7\d\d vs ₹5\d\d a day\)\.$')));
    });

    test('finds sleep → mood', () {
      final l = links.firstWhere((l) => l.id == 'short-sleep|mood');
      expect(l.text, 'Your mood is 1.0 lower on days after under 6h of sleep (3.0 vs 4.0 out of 5).');
    });

    test('never links an area with itself', () {
      expect(links.where((l) => l.from == l.to), isEmpty);
      expect(links.any((l) => l.id.startsWith('low-mood|') && (l.metric == 'mood' || l.metric == 'energy')), false);
    });

    test('no link from noise', () {
      expect(links.any((l) => l.metric == 'energy' && l.sure), false);
    });
  });

  group('workout gaps', () {
    test('mood after 3+ days without a workout', () {
      // Workouts in bursts; the mood is lower once three days pass without one.
      final workouts = <String>{};
      for (var i = 0; i < dates.length; i++) {
        if (i % 8 < 3) workouts.add(dates[i]);
      }
      final f = workoutGapFactor(workouts, today)!;
      final e = [
        for (final d in dates) {'entry_date': d, 'mood': f.factor.on(d) == true ? 2 : 4, 'bedtime': '23:00', 'wake_time': '07:00'}
      ];
      final r = buildRows(dates, e, const []);
      final found = findLifeLinks(dates, r, [f], money);
      final mood = found.firstWhere((l) => l.id == 'workout-gap|mood');
      expect(mood.text, 'Your mood is 2.0 lower after 3+ days without a workout (2.0 vs 4.0 out of 5).');
      expect(mood.from, 'fitness');
    });

    test('nothing before the first workout', () {
      final f = workoutGapFactor({addDays(today, -10)}, today)!;
      expect(f.factor.on(addDays(today, -12)), isNull);
      expect(f.factor.on(addDays(today, -8)), isNull);
      expect(f.factor.on(addDays(today, -7)), false);
      expect(f.factor.on(addDays(today, -6)), true);
      expect(workoutGapFactor({}, today), isNull);
    });
  });

  group('habit days', () {
    final h1 = Habit(id: 'a', name: 'Read', startDate: dates.first);
    final h2 = Habit(id: 'b', name: 'Walk', startDate: dates.first);
    test('80% of due habits counts, paused habits don\'t', () {
      final d = addDays(today, -3);
      final logs = {
        'a': {d: HabitLog(habitId: 'a', date: d, status: 'done')},
        'b': {d: HabitLog(habitId: 'b', date: d, status: 'pause')},
      };
      final f = habitDayFactor([h1, h2], logs, today)!;
      expect(f.factor.on(d), true);
      expect(f.factor.on(addDays(today, -2)), false);
      expect(f.factor.on(today), isNull, reason: 'today is not over yet');
    });
  });

  test('one pair of areas cannot fill the list', () {
    LifeLink l(String id, String from, String to) =>
        LifeLink(id: id, from: from, to: to, metric: 'mood', text: id, good: true, strength: 'strong', nA: 5, nB: 5, q: 0.01, size: 1);
    final v = varied([l('1', 'sleep', 'mind'), l('2', 'sleep', 'mind'), l('3', 'sleep', 'mind'), l('4', 'sleep', 'money')]);
    expect(v.map((x) => x.id), ['1', '2', '4']);
  });

  test('top link needs two weeks of check-ins', () {
    final link = LifeLink(id: 'x', from: 'sleep', to: 'money', metric: 'spend', text: 't', good: false, strength: 'likely', nA: 9, nB: 9, q: 0.08, size: 2);
    expect(LifeLinks(links: [link], checkins: patternMinDays - 1).top, isNull);
    expect(LifeLinks(links: [link], checkins: patternMinDays).top, link);
  });

  test('describeLink falls back without a baseline', () {
    final c = Comparison(300, 300, 0, 6, 6, 0.01);
    expect(describeLink('spend', 'on x', c, money), 'You spend ₹300 more on x (₹300 vs ₹0 a day).');
  });

  group('quick check-in', () {
    test('spend presets fit the currency', () {
      expect(spendPresets('INR'), [50, 100, 200, 500]);
      expect(spendPresets('USD'), [5, 10, 20, 50]);
    });
    test('knows when nothing changed', () {
      expect(QuickCheckin().isEmpty, true);
      expect(QuickCheckin(spend: 0).isEmpty, true);
      expect(QuickCheckin(ratings: (mood: null, energy: 3)).isEmpty, false);
      expect(QuickCheckin(habits: {'a': false}).isEmpty, false);
    });
  });
}
