import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/bar_chart.dart';
import 'package:selfstacker/core/config.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/core/server.dart';
import 'package:selfstacker/core/theme.dart';
import 'package:selfstacker/data/api.dart';
import 'package:selfstacker/data/demo_api.dart';
import 'package:selfstacker/data/demo_rows.dart';
import 'package:selfstacker/data/demo_server.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/money/money_store.dart';
import 'package:selfstacker/features/onboarding/focus_screen.dart';
import 'package:selfstacker/features/settings/settings_screen.dart';
import 'package:selfstacker/features/shell/home_shell.dart';
import 'package:selfstacker/features/shell/me_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every call fails, like a phone with no signal.
class _OfflineApi implements Api {
  @override
  dynamic noSuchMethod(Invocation i) => Future<Never>.error(const SocketException('offline'));
}

/// Remembers the end date each screen asks for money up to.
class _MoneyRangeApi extends DemoApi {
  final ends = <String>[];
  @override
  Future<List<Txn>> transactions(String from, String to) {
    ends.add(to);
    return super.transactions(from, to);
  }
}

class _OfflineRows implements Rows {
  @override
  String get uid => 'me';
  @override
  dynamic noSuchMethod(Invocation i) => Future<Never>.error(const SocketException('offline'));
}

Widget _page(String title) => switch (title) {
      'Home' => HomeShell(themeMode: ValueNotifier(ThemeMode.light)),
      'First run' => FocusPickScreen(onDone: () {}),
      'Settings' => const SettingsScreen(),
      _ => pageByTitle(title, MoneyStore())!,
    };

/// Opens a page, lets it load, closes it, and returns what went wrong (overflows included).
Future<List<String>> _open(WidgetTester tester, String title, {required Size size, double text = 1, void Function()? then}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final problems = <String>{};
  final before = FlutterError.onError;
  FlutterError.onError = (d) => problems.add('${d.exceptionAsString().split('\n').first} ${RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch('$d')?.group(0) ?? ''}');
  try {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)), child: child!),
      home: _page(title),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    then?.call();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  } finally {
    FlutterError.onError = before;
  }
  return problems.toList();
}

void main() {
  final pages = {
    for (final (_, list) in spaces(MoneyStore())) ...list.map((s) => s.title),
    ...deeperSpaces().map((s) => s.title),
    'Lantern Lift',
    'First run',
    // These read the sign-in outside demo builds.
    if (Config.demo) ...['Home', 'Settings'],
  };

  // The real font: the test font's square letters would overflow everywhere.
  setUpAll(() async {
    final font = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      font.addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$weight.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
    }
    await font.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({'focus_asked_demo': true});
    Api.instance = DemoApi();
    Rows.instance = DemoRows();
    Server.demo = demoServer;
  });

  group('every page fits', () {
    for (final (name, size, text) in [('a small phone', const Size(320, 3000), 1.0), ('big text', const Size(360, 3000), 1.3), ('a desktop', const Size(1280, 900), 1.0)]) {
      for (final page in pages) {
        testWidgets('$page on $name', (tester) async => expect(await _open(tester, page, size: size, text: text), isEmpty));
      }
    }
  });

  group('offline', () {
    // Pages that read your data must say they couldn't, not spin forever or look empty.
    for (final page in [
      'Health', 'Fitness', 'Food', 'Focus', 'Time log', 'Journal', 'Trackers', 'Study', 'Learn', 'Goals', 'Projects', 'Notes', //
      'Bills', 'Net worth', 'Life admin', 'Watchlist', 'Travel', 'Things', 'Family', 'Your rhythm', 'Coach', 'Review', 'Experiments', 'History', 'Connected apps',
    ]) {
      testWidgets('$page offers to try again', (tester) async {
        Api.instance = _OfflineApi();
        Rows.instance = _OfflineRows();
        final problems = await _open(tester, page, size: const Size(390, 844), then: () {
          expect(find.text('Try again'), findsOneWidget);
          expect(find.byType(CircularProgressIndicator), findsNothing);
        });
        expect(problems, isEmpty);
      });
    }

    testWidgets('trying again once back online loads the page', (tester) async {
      Api.instance = _OfflineApi();
      Rows.instance = _OfflineRows();
      await tester.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: _page('Goals')));
      await tester.pump(const Duration(milliseconds: 300));
      Api.instance = DemoApi();
      Rows.instance = DemoRows();
      await tester.tap(find.text('Try again'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Run a half marathon'), findsOneWidget);
    });
  });

  testWidgets('the review and the coach count money logged today', (tester) async {
    final api = _MoneyRangeApi();
    final normal = Api.instance;
    Api.instance = api;
    addTearDown(() => Api.instance = normal);
    for (final page in ['Review', 'Coach']) {
      api.ends.clear();
      await _open(tester, page, size: const Size(360, 780));
      // The end date is not included, so today needs tomorrow as the end.
      expect(api.ends, isNotEmpty, reason: page);
      expect(api.ends.every((d) => d.compareTo(todayIso()) > 0), isTrue, reason: '$page asked up to ${api.ends}');
    }
  });

  testWidgets('a weight chart shows the latest value, and an empty one says so', (tester) async {
    Widget chart(List<num?> v) => MaterialApp(theme: buildTheme(Brightness.light), home: Scaffold(body: BarChart(values: v, line: true, goal: 72, format: (n) => '$n kg')));
    await tester.pumpWidget(chart([74.8, null, 73.1]));
    expect(find.text('Latest 73.1 kg'), findsOneWidget);
    expect(find.text('Goal 72 kg'), findsOneWidget);
    await tester.pumpWidget(chart([null, null]));
    expect(find.text('No data yet. It fills in as you log.'), findsOneWidget);
  });

  test('dates and repeats read naturally', () {
    expect([dueIn(-3), dueIn(-1), dueIn(0), dueIn(1), dueIn(12), dueIn(150), dueIn(830)], ['3 days overdue', '1 day overdue', 'Due today', 'Tomorrow', 'In 12 days', 'In 5 months', 'In 2 years']);
    expect([everyMonths(1), everyMonths(6), everyMonths(12), everyMonths(120)], ['every month', 'every 6 months', 'every year', 'every 10 years']);
    expect(dueDate('2029-04-02', '2026-12-24'), '2 Apr 2029');
    expect(dueDate('2026-12-30', '2026-12-24'), '30 Dec');
  });
}
