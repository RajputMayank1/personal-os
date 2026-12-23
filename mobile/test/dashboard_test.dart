import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/charts.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/core/prefs.dart';
import 'package:selfstacker/core/theme.dart';
import 'package:selfstacker/data/api.dart';
import 'package:selfstacker/data/demo_api.dart';
import 'package:selfstacker/data/demo_rows.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/dashboard/dashboard_calc.dart';
import 'package:selfstacker/features/dashboard/dashboard_screen.dart';
import 'package:selfstacker/features/dashboard/scene.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const today = '2026-12-23';

/// Days before today, each slept 23:00 to 07:00 (8 h) with energy 3, give or take [wobble].
Map<String, DailyEntry> usual(int days, {Map<String, dynamic>? now, bool wobble = false}) => {
      for (var i = 1; i <= days; i++)
        addDays(today, -i): DailyEntry(addDays(today, -i), {'bedtime': '23:00', 'wake_time': wobble ? (i.isEven ? '06:00' : '08:00') : '07:00', 'energy': 3, 'stress': 3}),
      if (now != null) today: DailyEntry(today, now),
    };

/// A server with no heart readings.
class _Vitals extends DemoRows {
  @override
  Future<List<Map<String, dynamic>>> list(String table, {Map<String, Object?> eq = const {}, String? order, bool ascending = true, int? limit, int offset = 0, String? gteColumn, String? gteValue}) async =>
      table == 'synced_vitals' ? const [] : super.list(table, eq: eq, order: order, ascending: ascending, limit: limit, offset: offset, gteColumn: gteColumn, gteValue: gteValue);
}

/// A server where the synced_vitals migration hasn't been run.
class _NoVitalsTable extends DemoRows {
  @override
  Future<List<Map<String, dynamic>>> list(String table, {Map<String, Object?> eq = const {}, String? order, bool ascending = true, int? limit, int offset = 0, String? gteColumn, String? gteValue}) async => table == 'synced_vitals'
      ? throw const PostgrestException(message: 'Could not find the table', code: 'PGRST205')
      : super.list(table, eq: eq, order: order, ascending: ascending, limit: limit, offset: offset, gteColumn: gteColumn, gteValue: gteValue);
}

class _BrokenMeals extends DemoRows {
  @override
  Future<List<Map<String, dynamic>>> list(String table, {Map<String, Object?> eq = const {}, String? order, bool ascending = true, int? limit, int offset = 0, String? gteColumn, String? gteValue}) =>
      table == 'meals' ? Future.error(Exception('down')) : super.list(table, eq: eq, order: order, ascending: ascending, limit: limit, offset: offset, gteColumn: gteColumn, gteValue: gteValue);
}

void main() {
  group('readiness', () {
    test('a day like your usual is 50', () {
      final r = Readiness.from(usual(30, now: {'bedtime': '23:00', 'wake_time': '07:00', 'energy': 3, 'stress': 3}), today);
      expect(r.score, 50);
      expect(r.word, 'on track');
      expect(r.factors.map((f) => f.id), ['sleep', 'energy', 'stress']);
    });

    test('heart readings count when there are any, and change nothing when there are none', () {
      final days = usual(30, now: {'energy': 3});
      Map<String, Vitals> heart(num hrv, num bpm, {int nights = 30}) => {
            for (var i = 1; i <= nights; i++) addDays(today, -i): Vitals(hrvMs: 50 + i % 2 * 2, restingBpm: 58),
            today: Vitals(hrvMs: hrv, restingBpm: bpm),
          };
      final plain = Readiness.from(days, today);
      expect(plain.score, 50);
      final good = Readiness.from(days, today, vitals: heart(60, 54)), bad = Readiness.from(days, today, vitals: heart(38, 66));
      expect(good.score, greaterThan(50));
      expect(bad.score, lessThan(50));
      expect(bad.factors.map((f) => f.id), containsAll(['hrv', 'resting']));
      expect(suggestionFor(bad), contains('eart rate'));
      // Too few nights to have a usual: the score is what it was without them.
      expect(Readiness.from(days, today, vitals: heart(38, 66, nights: 3)).score, plain.score);
      // Readings alone are enough for a score.
      expect(Readiness.from(const {}, today, vitals: heart(60, 54)).score, greaterThan(50));
    });

    test('less sleep pulls it down, and less stress lifts it', () {
      final short = Readiness.from(usual(30, now: {'bedtime': '01:00', 'wake_time': '06:00'}, wobble: true), today);
      expect(short.score, lessThan(25));
      final calm = Readiness.from(usual(30, now: {'stress': 1}), today);
      expect(calm.score, greaterThan(50));
      expect(calm.factors.single.z, greaterThan(0));
    });

    test('stays between 0 and 100 however unusual the day', () {
      expect(Readiness.from(usual(30, now: {'bedtime': '05:00', 'wake_time': '06:00', 'energy': 1, 'stress': 5}), today).score, 0);
      expect(Readiness.from(usual(30, now: {'bedtime': '21:00', 'wake_time': '09:00', 'energy': 5, 'stress': 1}), today).score, 100);
    });

    test('no score without a week to compare with, or with nothing logged today', () {
      final few = Readiness.from(usual(6, now: {'energy': 4}), today);
      expect(few.score, isNull);
      expect(few.baseline, 6);
      expect(few.logged, isTrue);
      final none = Readiness.from(usual(30), today);
      expect(none.score, isNull);
      expect(none.logged, isFalse);
    });

    test('days older than 60 are not part of your usual', () {
      final old = {for (var i = 61; i < 90; i++) addDays(today, -i): DailyEntry(addDays(today, -i), {'energy': 1}), today: DailyEntry(today, {'energy': 3})};
      expect(Readiness.from(old, today).score, isNull);
    });
  });

  test('the trend judges each day against the days before it', () {
    final t = readinessTrend(usual(30, now: {'energy': 5}), today);
    expect(t.length, 14);
    expect(t[12], 50);
    expect(t.last, greaterThan(50));
    // Ten days of history: the first days have no week to compare with.
    final young = readinessTrend(usual(10), today);
    expect(young.first, isNull);
    expect(young[12], 50);
  });

  test('the suggestion follows what is furthest from your usual', () {
    String? tip(Map<String, dynamic> now) => suggestionFor(Readiness.from(usual(30, now: now), today));
    expect(tip({'bedtime': '01:00', 'wake_time': '07:00', 'energy': 3}), contains('Short on sleep by 2h'));
    expect(tip({'energy': 5}), contains('above your usual'));
    expect(tip({'energy': 3}), contains('typical day'));
    expect(suggestionFor(Readiness.from(usual(3, now: {'energy': 3}), today)), isNull);
  });

  test('the sky follows the clock', () {
    expect([for (final h in [0, 4, 5, 8, 16, 17, 20, 23]) skyAt(h)], [SkyTime.night, SkyTime.night, SkyTime.dawn, SkyTime.day, SkyTime.day, SkyTime.dusk, SkyTime.night, SkyTime.night]);
  });

  test('the plan runs in time order, untimed things after, check-in last', () {
    final plan = planFor(
      today: today,
      entry: DailyEntry(today, {'wake_time': '06:50:00'}),
      tasks: [
        Task(id: 'a', title: 'Gym', done: false, dueDate: today, dueTime: '18:30'),
        Task(id: 'b', title: 'Report', done: true, focusDate: today),
        Task(id: 'b', title: 'Report', done: true, focusDate: today),
        Task(id: 'c', title: 'Bill', done: false, dueDate: '2026-12-20', dueTime: '09:00'),
        Task(id: 'd', title: 'Later', done: false, dueDate: '2026-12-30'),
        Task(id: 'e', title: 'Someday', done: false),
      ],
      focus: [
        TimeEntry(id: 'f', label: 'Writing', startedAt: DateTime(2026, 12, 23, 10), endedAt: DateTime(2026, 12, 23, 10, 50)),
        TimeEntry(id: 'g', label: 'Old', startedAt: DateTime(2026, 12, 22, 10), endedAt: DateTime(2026, 12, 22, 11)),
      ],
    );
    expect(plan.map((x) => x.title), ['Woke up', 'Writing · 50m', 'Gym', 'Report', 'Bill', 'Check in']);
    expect(plan[0].time, '06:50');
    expect(plan[4].overdue, isTrue);
    expect(plan[nextInPlan(plan, '12:00')!].title, 'Gym');
    // Past the gym slot it's still the first thing not done.
    expect(plan[nextInPlan(plan, '20:00')!].title, 'Gym');
    expect(nextInPlan([const PlanItem('x', done: true)], '12:00'), isNull);
  });

  test('habits: weekly-count ones only count once done, paused days not at all', () {
    final habits = [
      Habit(id: 'a', name: 'Walk', startDate: '2026-01-01'),
      Habit(id: 'b', name: 'Swim', startDate: '2026-01-01', perWeek: 3),
      Habit(id: 'c', name: 'Read', startDate: '2026-01-01'),
    ];
    expect(habitsOn(today, habits, {}), (0, 2));
    expect(habitsOn(today, habits, {'b|$today': 'done', 'c|$today': 'pause'}), (1, 2));
  });

  test('money: running total, what is left a day, and going over', () {
    Txn tx(String d, num a, [String type = 'expense']) => Txn(id: '$d$a', date: d, amount: a, type: type, accountId: 'x');
    final txns = [tx('2026-12-01', 1000), tx('2026-12-23', 500), tx('2026-12-02', 9000, 'income'), tx('2026-11-30', 700), tx('2026-12-24', 50)];
    final m = MonthMoney.from(txns, today, 3300);
    expect(m.running.length, 23);
    expect(m.running.first, 1000);
    expect(m.spent, 1500);
    expect(m.perDay, 200); // 1,800 over the 9 days from the 23rd to the 31st
    expect(MonthMoney.from(txns, today, 1000).left, -500);
    expect(MonthMoney.from(txns, today, null).perDay, isNull);
  });

  test('counts down to the nearest date still ahead', () {
    expect(nearest([const Countdown('past', '', -1), const Countdown('far', '', 90), const Countdown('near', '', 8)])!.title, 'near');
    expect(nearest([const Countdown('past', '', -1)]), isNull);
  });

  group('screen', () {
    // The real font: the test font's lines are shorter, which hides overflows.
    setUpAll(() async {
      final font = FontLoader('Roboto');
      for (final weight in ['Regular', 'Medium', 'Bold']) {
        font.addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$weight.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
      }
      await font.load();
    });

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      SceneChoice.on.value = true;
      Api.instance = DemoApi();
      Rows.instance = DemoRows();
      Prefs.hidden.value = {};
    });
    tearDown(() => Prefs.hidden.value = {});

    Future<void> pump(WidgetTester tester, Size size, {double text = 1, Brightness b = Brightness.light}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(b),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
        home: const DashboardScreen(),
      ));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }

    // A tile that doesn't fit throws an overflow error, which fails these.
    for (final (name, size, text) in [
      ('small phone', const Size(320, 640), 1.0),
      // Tall enough to lay out every tile, not only the first screenful.
      ('small phone, full page', const Size(320, 2400), 1.0),
      ('phone, larger text, full page', const Size(360, 2400), 1.3),
      ('phone', const Size(390, 844), 1.0),
      ('phone, large text', const Size(390, 844), 1.6),
      ('tablet', const Size(820, 1180), 1.0),
      ('tablet, large text', const Size(820, 1180), 1.5),
      ('laptop', const Size(1280, 720), 1.0),
      ('desktop', const Size(1440, 900), 1.0),
      ('desktop, large text', const Size(1440, 900), 1.5),
    ]) {
      testWidgets('fits on a $name', (tester) async {
        await pump(tester, size, text: text);
        expect(find.textContaining('Readiness is', findRichText: true), findsOneWidget);
        expect(find.text('Sleep'), findsWidgets);
      });
    }

    testWidgets('everything is on one screen on a laptop', (tester) async {
      await pump(tester, const Size(1280, 720));
      for (final t in ['Steps', 'Weight', 'Habits', 'Deep work', 'Spent', 'Food', 'Working towards', "Today's plan"]) {
        final box = tester.getRect(find.text(t).last);
        expect(box.bottom <= 720 && box.right <= 1280, isTrue, reason: t);
      }
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(scroll.position.maxScrollExtent, 0);
    });

    testWidgets('text over the mountains is light even when the app is in light mode', (tester) async {
      await pump(tester, const Size(1440, 900));
      expect(tester.widget<Text>(find.text('79%')).style!.color, scenePalette.muted);
    });

    testWidgets('the background can be switched, and is remembered', (tester) async {
      await pump(tester, const Size(390, 844));
      expect(find.byType(MountainScene), findsOneWidget);
      await tester.tap(find.byTooltip('Plain background'));
      await tester.pumpAndSettle();
      expect(find.byType(MountainScene), findsNothing);
      expect((await SharedPreferences.getInstance()).getBool('dashboard_scene'), isFalse);
    });

    testWidgets('areas you switched off are left out', (tester) async {
      Prefs.hidden.value = {'money', 'health', 'food', 'focus'};
      await pump(tester, const Size(1440, 900));
      for (final t in ['Spent', 'Steps', 'Weight', 'Water', 'Food', 'Deep work']) {
        expect(find.text(t), findsNothing, reason: t);
      }
      expect(find.text('Habits'), findsOneWidget);
    });

    for (final (name, rows) in [('no readings', _Vitals.new), ('no table on the server yet', _NoVitalsTable.new)]) {
      testWidgets('works without heart data: $name', (tester) async {
        Rows.instance = rows();
        await pump(tester, const Size(1440, 900));
        expect(find.textContaining('Readiness is', findRichText: true), findsOneWidget);
        expect(find.text('HRV'), findsNothing);
        expect(find.text('Resting HR'), findsNothing);
        expect(find.textContaining("Couldn't load"), findsNothing);
      });
    }

    // The fullest day: every rating given and both heart readings, so readiness has all seven parts.
    for (final (name, size, text) in [
      ('phone, full page', const Size(320, 2400), 1.0),
      ('phone, large text, full page', const Size(390, 3600), 1.6),
      ('tablet', const Size(820, 1180), 1.0),
      ('tablet, large text', const Size(820, 1180), 1.5),
      ('laptop', const Size(1280, 720), 1.0),
      ('narrow desktop, large text', const Size(1140, 720), 1.5),
      ('desktop', const Size(1440, 900), 1.0),
    ]) {
      testWidgets('the fullest day fits on a $name', (tester) async {
        await tester.runAsync(() => Api.instance.saveEntry(todayIso(), {'bedtime': '01:30', 'wake_time': '06:10', 'sleep_quality': 2, 'energy': 2, 'stress': 5, 'mood': 2}));
        await pump(tester, size, text: text);
        for (final t in ['Sleep quality', 'Energy', 'Stress', 'HRV', 'Resting HR']) {
          expect(find.text(t), findsWidgets, reason: t);
        }
        expect(tester.getSize(find.byType(Ring).first).height, greaterThan(90));
      });
    }

    testWidgets('heart readings show as tiles and in readiness', (tester) async {
      await pump(tester, const Size(1440, 900));
      expect(find.text('HRV'), findsNWidgets(2));
      expect(find.text('Resting HR'), findsNWidgets(2));
      expect(find.text('52 ms'), findsWidgets);
    });

    testWidgets('a part that fails to load is named, not shown as zero', (tester) async {
      Rows.instance = _BrokenMeals();
      await pump(tester, const Size(1440, 900));
      expect(find.textContaining("Couldn't load food"), findsOneWidget);
    });

    testWidgets('tapping a task in the plan ticks it off', (tester) async {
      await pump(tester, const Size(1440, 1000));
      final row = find.text('Call the bank about the card');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect((await tester.runAsync(() => Api.instance.topTasks(todayIso())))!.firstWhere((t) => t.id == 'k2').done, isTrue);
    });
  });
}
