import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/core/theme.dart';
import 'package:selfstacker/data/api.dart';
import 'package:selfstacker/data/demo_api.dart';
import 'package:selfstacker/data/demo_rows.dart';
import 'package:selfstacker/features/futures/futures_calc.dart';
import 'package:selfstacker/features/futures/futures_data.dart';
import 'package:selfstacker/features/futures/futures_screen.dart';
import 'package:selfstacker/features/memories/memories_data.dart';
import 'package:selfstacker/features/memories/private_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory dir;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('futures');
    PrivateStore.rootOverride = dir;
    Api.instance = DemoApi();
    Rows.instance = DemoRows();
  });
  tearDown(() {
    PrivateStore.rootOverride = null;
    dir.deleteSync(recursive: true);
  });

  Future<void> open(WidgetTester t, {double width = 412}) async {
    t.view.physicalSize = Size(width, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: const FuturesScreen()));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
  }

  testWidgets('choosing a future adds its habits, seals the letter and starts tracking', (t) async {
    await open(t);
    expect(find.text('Same you, two roads'), findsOneWidget);
    await t.tap(find.text('Well rested'));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Choose this future'));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('In bed by'), findsOneWidget);

    // Real files are written, so this part runs outside the fake clock.
    await t.runAsync(() async {
      await t.tap(find.text('Start from today'));
      for (var i = 0; i < 40 && (await FutureStore.chosen() == null || (await Memories.letters()).isEmpty); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await t.pump(const Duration(milliseconds: 200));
      }
      final c = (await FutureStore.chosen())!;
      expect(c.on, todayIso());
      expect(c.to.keys, {LeverId.sleep, LeverId.steps});
      final habits = await Api.instance.habits();
      expect(habits.where((h) => h.name.startsWith('In bed by')), hasLength(1));
      expect(habits.where((h) => h.goalUnit == 'steps').single.name, startsWith('Walk '));
      expect((await Memories.letters()).single.opensOn, c.until);
    });
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.text('The road you chose'), findsOneWidget);
    expect(find.textContaining('DAY 1 OF'), findsOneWidget);
  });

  testWidgets('nothing overflows on a small phone, a tablet, or with big text', (t) async {
    for (final w in [320.0, 1000.0]) {
      await t.pumpWidget(const SizedBox());
      await open(t, width: w);
      await t.tap(find.text('If I let it slide'));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1)); // the button shrinks away
      expect(find.text('Choose this future'), findsNothing); // only better futures can be chosen
      expect(t.takeException(), isNull);
    }
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(const SizedBox());
    await open(t, width: 360);
    expect(t.takeException(), isNull);
  });

  testWidgets('a new account is told what to log', (t) async {
    Api.instance = _Empty();
    Rows.instance = _NoRows();
    await open(t);
    expect(find.textContaining('A week of days'), findsOneWidget);
    expect(find.textContaining('bed and wake times'), findsOneWidget);
    expect(find.text('Choose this future'), findsNothing);
  });
}

class _Empty extends DemoApi {
  @override
  Future<List<Never>> entries(String from, String to) async => [];
  @override
  Future<List<Never>> transactions(String from, String to) async => [];
  @override
  Future<List<Never>> timeEntries(DateTime since) async => [];
}

class _NoRows extends DemoRows {
  @override
  Future<List<Map<String, dynamic>>> list(String table, {Map<String, Object?> eq = const {}, String? order, bool ascending = true, int? limit, int offset = 0, String? gteColumn, String? gteValue}) async => [];
}
