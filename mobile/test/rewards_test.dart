import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/home_widgets.dart';
import 'package:selfstacker/core/prefs.dart';
import 'package:selfstacker/core/quotes.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/rewards/lantern_game.dart';
import 'package:selfstacker/features/rewards/rewards_calc.dart';
import 'package:selfstacker/features/rewards/rewards_store.dart';

void main() {
  group('levels', () {
    test('need 0, 100, 300, 600 XP', () {
      expect([for (var l = 1; l <= 4; l++) xpForLevel(l)], [0, 100, 300, 600]);
      expect(levelFor(0), 1);
      expect(levelFor(99), 1);
      expect(levelFor(100), 2);
      expect(levelFor(650), 4);
    });

    test('progress into the level', () {
      final l = LevelInfo(150);
      expect(l.level, 2);
      expect(l.into, 50);
      expect(l.span, 200);
      expect(l.toNext, 150);
      expect(l.progress, closeTo(0.25, 1e-9));
      expect(l.title, 'Sprout');
      expect(levelTitle(99), 'Legend');
    });
  });

  group('XP ledger', () {
    test('counts each award once and keeps the total when old ones drop off', () {
      final s = RewardsStore.instance..restore({});
      final day = awardsFor(date: '2026-12-10', checkedIn: true, habitsDone: ['a', 'b'], tasksDone: ['t1'], dayComplete: true);
      expect(s.apply(day, '2026-12-10'), Xp.checkin + 2 * Xp.habit + Xp.task + Xp.dayComplete);
      expect(s.apply(day, '2026-12-10'), 0);
      final total = s.xp;
      // 80 days later the log is pruned, the XP stays.
      s.apply(const [], '2027-03-01');
      expect(s.xp, total);
      expect(s.has('checkin|2026-12-10'), false);
    });

    test('round-trips through JSON', () {
      final s = RewardsStore.instance..restore({});
      s.apply([const Award('game|2026-12-10', '2026-12-10', 25)], '2026-12-10');
      s.gameBest = 240;
      final j = s.toJson();
      s.restore({});
      expect(s.xp, 0);
      s.restore(j);
      expect(s.xp, 25);
      expect(s.gameBest, 240);
      expect(s.daysWith('game|', '2026-12-07', '2026-12-13'), 1);
      expect(s.xpBetween('2026-12-10', '2026-12-10'), 25);
    });

    test('game XP is between 5 and 40', () {
      expect(Xp.forGame(0), 5);
      expect(Xp.forGame(120), 24);
      expect(Xp.forGame(9999), 40);
    });
  });

  group('day goals', () {
    test('skip what has nothing in it', () {
      final g = dayGoals(checkedIn: false, habitsDue: 0, habitsDone: 0, tasks: 0, tasksDone: 0);
      expect(g.map((x) => x.id), ['checkin']);
      expect(dayComplete(g), false);
    });

    test('complete only when every goal is done', () {
      var g = dayGoals(checkedIn: true, habitsDue: 3, habitsDone: 2, tasks: 3, tasksDone: 3);
      expect(g.map((x) => x.id), ['checkin', 'habits', 'tasks']);
      expect(dayComplete(g), false);
      expect(g[1].detail, '2/3');
      g = dayGoals(checkedIn: true, habitsDue: 3, habitsDone: 3, tasks: 3, tasksDone: 3);
      expect(dayComplete(g), true);
    });

    test('habits switched off leave the habits goal out', () {
      final g = dayGoals(checkedIn: true, habitsDue: 3, habitsDone: 0, tasks: 0, tasksDone: 0, habitsOn: false);
      expect(dayComplete(g), true);
    });
  });

  group('badges', () {
    test('weeks start on Monday', () {
      expect(weekStart('2026-12-10'), '2026-12-07'); // Thursday
      expect(weekStart('2026-12-07'), '2026-12-07');
      expect(weekStart('2026-12-13'), '2026-12-07'); // Sunday
    });

    test('earned from this week', () {
      final b = {
        for (final x in weekBadges(checkins: 5, habitsDue: 10, habitsDone: 8, completeDays: 1, gameDays: 3, waterDays: 0, weekXp: 120)) x.id: x,
      };
      expect(b['evenings']!.earned, true);
      expect(b['habits']!.earned, true);
      expect(b['complete']!.earned, false);
      expect(b['complete']!.progress, closeTo(1 / 3, 1e-9));
      expect(b['lanterns']!.earned, true);
      expect(b['xp']!.earned, false);
    });

    test('habit hero needs at least 5 habits due', () {
      final b = weekBadges(checkins: 0, habitsDue: 2, habitsDone: 2, completeDays: 0, gameDays: 0, waterDays: 0, weekXp: 0).firstWhere((x) => x.id == 'habits');
      expect(b.earned, false);
    });
  });

  group('Lantern Lift', () {
    test('lanterns rise, taps light them and score, misses break the combo', () {
      final g = LanternGame(rng: math.Random(1))..size = const Size(400, 800);
      for (var i = 0; i < 40; i++) {
        g.tick(0.05);
      }
      expect(g.lanterns, isNotEmpty);
      final l = g.lanterns.firstWhere((l) => !l.lit);
      final at = g.posOf(l);
      final pts = g.tap(Offset(at.dx * 400, at.dy * 800));
      expect(pts, l.points);
      expect(g.score, l.points);
      expect(g.lanternsLit, 1);
      expect(g.stars, hasLength(1));
      expect(g.tap(const Offset(-100, -100)), isNull);
    });

    test('quick taps build a multiplier', () {
      final g = LanternGame(rng: math.Random(3))..size = const Size(400, 800);
      var lit = 0;
      for (var i = 0; i < 400 && lit < 7; i++) {
        g.tick(0.05);
        for (final l in g.lanterns.where((l) => !l.lit && l.y < 0.9).toList()) {
          final at = g.posOf(l);
          if (g.tap(Offset(at.dx * 400, at.dy * 800)) != null) lit++;
          break;
        }
      }
      expect(g.bestCombo, greaterThanOrEqualTo(3));
      expect(g.multiplier, greaterThan(1));
    });

    test('ends after the time runs out; blossoms add time', () {
      final g = LanternGame(rng: math.Random(5), duration: 1);
      g.tick(0.1);
      final blossom = Lantern(99, 0.5, 0.5, 0.1, 0, LanternKind.blossom);
      g.lanterns.add(blossom);
      final at = g.posOf(blossom);
      g.tap(Offset(at.dx * g.size.width, at.dy * g.size.height));
      expect(g.duration, 3);
      for (var i = 0; i < 40; i++) {
        g.tick(0.1);
      }
      expect(g.over, true);
      expect(g.tap(Offset.zero), isNull);
    });
  });

  test('widget extras: score, level, top 3, water and quote', () {
    Prefs.hidden.value = {};
    final snap = RewardsSnapshot(
      goals: dayGoals(checkedIn: true, habitsDue: 0, habitsDone: 0, tasks: 2, tasksDone: 2),
      level: LevelInfo(150),
      badges: const [],
      todayXp: 40,
      playedToday: false,
      gameBest: 0,
    );
    final e = HomeWidgets.extras(
      date: '2026-12-10',
      rewards: snap,
      lifeScore: 72,
      streak: 6,
      tasks: [Task(id: 'x', title: 'Ship it', done: true), Task(id: 'y', title: 'Call mum', done: true)],
      waterMl: 1250,
      waterGoal: 2500,
    );
    expect(e['life_score'], 72);
    expect(e['level'], 2);
    expect(e['xp_pct'], 25);
    expect(e['game_ready'], true);
    expect(e['streak'], 6);
    expect(e['task_0_title'], 'Ship it');
    expect(e['task_2_id'], isNull);
    expect(e['tasks_done'], 2);
    expect(e['water_text'], '1.25 of 2.5 L');
    expect(e['water_pct'], 50);
    expect(e['quote'], quoteFor('2026-12-10').$1);
    expect(HomeWidgets.all.length, 8);
  });
}
