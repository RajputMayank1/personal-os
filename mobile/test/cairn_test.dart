import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/core/theme.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/cairn/cairn_calc.dart';
import 'package:selfstacker/features/cairn/cairn_moment.dart';
import 'package:selfstacker/features/cairn/cairn_stack.dart';
import 'package:selfstacker/features/cairn/weekly_cairn_shelf.dart';
import 'package:selfstacker/features/habits/habits_store.dart';

const today = '2026-12-13'; // a Sunday

Habit habit(String id, String name, {String? emoji, String time = 'any', int days = 127, int? perWeek, String? autoFrom, num? money}) =>
    Habit(id: id, name: name, emoji: emoji, startDate: '2026-11-01', timeOfDay: time, days: days, perWeek: perWeek, autoFrom: autoFrom, moneyPerDay: money);

HabitLog done(String id, String date, [int? hour]) =>
    HabitLog(habitId: id, date: date, status: 'done', at: hour == null ? null : DateTime(2026, 12, int.parse(date.substring(8)), hour));

Map<String, Map<String, HabitLog>> index(List<HabitLog> logs) {
  final m = <String, Map<String, HabitLog>>{};
  for (final l in logs) {
    (m[l.habitId] ??= {})[l.date] = l;
  }
  return m;
}

void main() {
  group('domains', () {
    test('auto-ticked habits follow their source', () {
      expect(cairnDomain(habit('a', 'Anything', autoFrom: 'steps')), CairnDomain.health);
      expect(cairnDomain(habit('a', 'Anything', autoFrom: 'reading')), CairnDomain.focus);
    });

    test('names map to the four life areas', () {
      expect(cairnDomain(habit('a', 'Drink water')), CairnDomain.health);
      expect(cairnDomain(habit('a', 'Morning run')), CairnDomain.health);
      expect(cairnDomain(habit('a', 'Read 10 pages')), CairnDomain.focus);
      expect(cairnDomain(habit('a', 'Study for 1 hour')), CairnDomain.focus);
      expect(cairnDomain(habit('a', 'No-spend day')), CairnDomain.money);
      expect(cairnDomain(habit('a', 'Stay under budget')), CairnDomain.money);
      expect(cairnDomain(habit('a', 'Meditate')), CairnDomain.mood);
      expect(cairnDomain(habit('a', 'Journal before bed')), CairnDomain.mood);
    });

    test('emoji decides when the name does not, and focus is the fallback', () {
      expect(cairnDomain(habit('a', 'Sit quietly', emoji: '🧘')), CairnDomain.mood);
      expect(cairnDomain(habit('a', 'Something new')), CairnDomain.focus);
    });

    test('a build habit that saves money is a money stone', () {
      expect(cairnDomain(habit('a', 'Make coffee at home', money: 120)), CairnDomain.money);
    });
  });

  group('a day\'s stack', () {
    final habits = [
      habit('w', 'Drink water', emoji: '💧', time: 'morning'),
      habit('r', 'Read', emoji: '📖', time: 'evening'),
      habit('m', 'Meditate', emoji: '🧘', time: 'morning'),
      habit('g', 'Gym', perWeek: 3),
    ];

    test('stones stack in the order they were ticked', () {
      final day = cairnDay(habits, index([done('r', today, 7), done('w', today, 9), done('m', today, 8)]), today, today);
      expect(day.stones.map((s) => s.habitId), ['r', 'm', 'w']);
      expect(day.isToday, isTrue);
    });

    test('without times, time of day orders them', () {
      final day = cairnDay(habits, index([done('r', today), done('w', today)]), today, today);
      expect(day.stones.map((s) => s.habitId), ['w', 'r']);
    });

    test('only done counts: skips and freezes add no stone', () {
      final logs = index([done('w', today), HabitLog(habitId: 'r', date: today, status: 'skip'), HabitLog(habitId: 'm', date: today, status: 'freeze')]);
      expect(cairnDay(habits, logs, today, today).stones.length, 1);
    });

    test('the halo needs every scheduled habit, but not the x-a-week ones', () {
      final most = index([done('w', today), done('r', today)]);
      expect(cairnDay(habits, most, today, today).complete, isFalse);
      final all = index([done('w', today), done('r', today), done('m', today)]);
      expect(cairnDay(habits, all, today, today).complete, isTrue);
    });

    test('a habit not due that day does not block the halo', () {
      final weekdays = [habit('w', 'Water'), habit('x', 'Weekday study', days: 62)]; // Mon-Fri
      expect(cairnDay(weekdays, index([done('w', today)]), today, today).complete, isTrue);
    });

    test('an empty day is never complete', () {
      expect(cairnDay(habits, {}, today, today).complete, isFalse);
    });
  });

  group('the week', () {
    test('seven days ending today, with totals and rolling consistency', () {
      final habits = [habit('w', 'Water'), habit('r', 'Read')];
      final logs = index([done('w', today), done('r', today), done('w', addDays(today, -2)), done('w', addDays(today, -9))]);
      final week = cairnWeek(habits, logs, today);
      expect(week.length, 7);
      expect(week.first.date, addDays(today, -6));
      expect(week.last.date, today);
      expect(cairnStones(week), 3);
      expect(cairnActiveDays(week), 2);
    });

    test('stone geometry tapers and sits on the baseline', () {
      expect(cairnStoneBottom(0), 0);
      expect(cairnStoneBottom(1), 12 + cairnGap);
      for (var i = 1; i < cairnShape.length; i++) {
        expect(cairnShape[i].$1, lessThan(cairnShape[i - 1].$1));
      }
      // Six stones plus the overflow spark fit the 96px stack zone.
      expect(cairnStoneBottom(cairnMaxVisible) + 6 + 6, lessThan(96));
    });
  });

  group('widgets', () {
    Widget wrap(Widget child, {Brightness b = Brightness.light}) => MaterialApp(theme: buildTheme(b), home: Scaffold(body: Center(child: SizedBox(width: 380, child: child))));

    testWidgets('a stack drops a new stone and lifts one away', (tester) async {
      const a = CairnStone(habitId: 'a', name: 'Water', emoji: '💧', domain: CairnDomain.health);
      const b = CairnStone(habitId: 'b', name: 'Read', emoji: '📖', domain: CairnDomain.focus);
      await tester.pumpWidget(wrap(const SizedBox(width: 50, child: CairnStack(stones: [a]))));
      expect(find.byType(AnimatedPositioned), findsOneWidget);
      await tester.pumpWidget(wrap(const SizedBox(width: 50, child: CairnStack(stones: [a, b]))));
      await tester.pumpAndSettle();
      expect(find.byType(AnimatedPositioned), findsNWidgets(2));
      await tester.pumpWidget(wrap(const SizedBox(width: 50, child: CairnStack(stones: [b]))));
      await tester.pump();
      expect(find.byType(AnimatedPositioned), findsNWidgets(2)); // fading out
      await tester.pumpAndSettle();
      expect(find.byType(AnimatedPositioned), findsOneWidget);
    });

    testWidgets('more than six stones show six and a spark', (tester) async {
      final stones = [for (var i = 0; i < 8; i++) CairnStone(habitId: '$i', name: 'H$i', emoji: null, domain: CairnDomain.values[i % 4])];
      await tester.pumpWidget(wrap(SizedBox(width: 50, child: CairnStack(stones: stones, complete: true))));
      await tester.pumpAndSettle();
      expect(find.byType(AnimatedPositioned), findsNWidgets(6));
      expect(find.byKey(const ValueKey('spark')), findsOneWidget);
    });

    testWidgets('the shelf counts stones and shows a tapped day', (tester) async {
      final store = HabitsStore()
        ..loading = false
        ..today = today
        ..habits = [habit('w', 'Water', emoji: '💧'), habit('r', 'Read', emoji: '📖')]
        ..logs = index([done('w', today, 8), done('r', today, 9), done('w', addDays(today, -1), 8)]);
      for (final b in Brightness.values) {
        await tester.pumpWidget(wrap(WeeklyCairnShelf(store: store), b: b));
        await tester.pumpAndSettle();
        expect(find.text('This week'), findsOneWidget);
        expect(find.text('3 stacked'), findsOneWidget);
        expect(find.textContaining('Stones on 2 of 7 days'), findsOneWidget);
      }
      await tester.tap(find.bySemanticsLabel(RegExp('^Sunday, today')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sun · 2 stones'), findsOneWidget);
      expect(find.textContaining('💧 Water'), findsOneWidget);
      // Untick: the store changes, the stack follows.
      store.logs['r']!.remove(today);
      await tester.pumpWidget(wrap(WeeklyCairnShelf(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('2 stacked'), findsOneWidget);
    });

    testWidgets('the check-in stone drop shows and closes by itself', (tester) async {
      final habits = [habit('w', 'Water'), habit('r', 'Read')];
      final before = cairnDay(habits, index([done('w', today, 8)]), today, today);
      final after = cairnDay(habits, index([done('w', today, 8), done('r', today, 9)]), today, today);
      await tester.pumpWidget(wrap(Builder(builder: (c) => TextButton(onPressed: () => showCairnDrop(c, before: before, after: after), child: const Text('go')))));
      await tester.tap(find.text('go'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Cairn complete'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Cairn complete'), findsNothing);
    });
  });
}
