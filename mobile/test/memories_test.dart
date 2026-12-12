import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/memories/memories_calc.dart';
import 'package:selfstacker/features/memories/private_store.dart';

VaultItem item(String id, VaultKind kind, {bool on = true}) => VaultItem(id: id, kind: kind, title: id, inNudges: on, createdAt: '2026-12-01');

void main() {
  group('missed days', () {
    test('nothing missed when active today', () => expect(missedDays('2026-12-12', '2026-12-12', evening: true), 0));
    test('today only counts as missed in the evening', () {
      expect(missedDays('2026-12-12', '2026-12-11', evening: false), 0);
      expect(missedDays('2026-12-12', '2026-12-11', evening: true), 1);
    });
    test('a few quiet days', () => expect(missedDays('2026-12-12', '2026-12-08', evening: false), 3));
    test('a brand-new user is never nudged', () => expect(missedDays('2026-12-12', null, evening: true), 0));
  });

  group('escalation', () {
    test('ladder', () {
      expect(levelFor(0), NudgeLevel.none);
      expect(levelFor(1), NudgeLevel.gentle);
      expect(levelFor(2), NudgeLevel.loved);
      expect(levelFor(3), NudgeLevel.voice);
      expect(levelFor(4), NudgeLevel.voice);
      expect(levelFor(5), NudgeLevel.why);
      expect(levelFor(12), NudgeLevel.why);
    });
    test('low mood stays soft', () => expect(levelFor(6, lowMood: true), NudgeLevel.soft));
  });

  group('picking an item', () {
    final items = [item('dream', VaultKind.dream), item('maa', VaultKind.person), item('voice', VaultKind.voice), item('why', VaultKind.why)];
    test('each level prefers its kind', () {
      expect(pickItem(items, NudgeLevel.gentle, '2026-12-12')!.id, 'dream');
      expect(pickItem(items, NudgeLevel.loved, '2026-12-12')!.id, 'maa');
      expect(pickItem(items, NudgeLevel.voice, '2026-12-12')!.id, 'voice');
      expect(pickItem(items, NudgeLevel.why, '2026-12-12')!.id, 'why');
    });
    test('falls back when a kind is missing', () {
      expect(pickItem([item('maa', VaultKind.person)], NudgeLevel.why, '2026-12-12')!.id, 'maa');
    });
    test('items switched off never come up', () {
      expect(pickItem([item('maa', VaultKind.person, on: false)], NudgeLevel.loved, '2026-12-12'), isNull);
    });
    test('rotates through several of a kind by day', () {
      final two = [item('a', VaultKind.person), item('b', VaultKind.person)];
      expect(pickItem(two, NudgeLevel.loved, '2026-12-12')!.id, isNot(pickItem(two, NudgeLevel.loved, '2026-12-13')!.id));
    });
  });

  group('nudge', () {
    final items = [item('maa', VaultKind.person), item('dream', VaultKind.dream)];
    test('comeback after two or more quiet days', () {
      final n = nudgeFor(items: items, active: {'2026-12-08', '2026-12-12'}, today: '2026-12-12', evening: false);
      expect(n.comeback, isTrue);
      expect(n.show, isTrue);
    });
    test('no comeback after a single gap day', () {
      final n = nudgeFor(items: items, active: {'2026-12-10', '2026-12-12'}, today: '2026-12-12', evening: false);
      expect(n.comeback, isFalse);
      expect(n.show, isFalse);
    });
    test('two quiet days shows a loved one', () {
      final n = nudgeFor(items: items, active: {'2026-12-09'}, today: '2026-12-12', evening: false);
      expect(n.missed, 2);
      expect(n.item!.id, 'maa');
      expect(n.headline, 'Do it for maa today.');
    });
    test('paused shows nothing', () {
      final n = nudgeFor(items: items, active: {'2026-12-01'}, today: '2026-12-12', evening: true, pausedUntil: '2026-12-14');
      expect(n.show, isFalse);
    });
  });

  group('notification plan', () {
    final items = [item('Maa', VaultKind.person), item('Thar', VaultKind.dream)];
    test('starts tomorrow when active today, and escalates', () {
      final plan = nudgePlan(today: '2026-12-12', lastActive: '2026-12-12', items: items, showNames: true);
      expect(plan.first.$1, '2026-12-13');
      expect(plan.first.$3, contains('Thar'));
      expect(plan[1].$2, contains('Maa'));
      expect(plan.length, 5);
    });
    test('hides names unless allowed', () {
      final plan = nudgePlan(today: '2026-12-12', lastActive: '2026-12-10', items: items, showNames: false);
      expect(plan.every((p) => !p.$2.contains('Maa') && !p.$3.contains('Thar')), isTrue);
    });
    test('includes tonight when nothing logged today', () {
      expect(nudgePlan(today: '2026-12-12', lastActive: '2026-12-11', items: items, showNames: false).first.$1, '2026-12-12');
    });
  });

  test('dream progress', () {
    expect(dreamProgress(250000, 1000000).$1, 0.25);
    final (p, years) = dreamProgress(400000, 1000000, perMonth: 25000);
    expect(p, 0.4);
    expect(years, 2);
    expect(dreamProgress(10, 0).$1, 0);
  });

  group('selfies', () {
    Selfie s(String d, String slot) => Selfie(date: d, slot: slot, file: '$d-$slot', takenAt: '');
    test('slot by hour', () {
      expect(slotForHour(7), 'morning');
      expect(slotForHour(14), 'morning');
      expect(slotForHour(22), 'night');
      expect(slotForHour(1), 'night');
    });
    test('timelapse frames in order, morning before night', () {
      final f = timelapseFrames([s('2026-12-02', 'night'), s('2026-12-01', 'night'), s('2026-12-02', 'morning')]);
      expect(f.map((x) => x.file), ['2026-12-01-night', '2026-12-02-morning', '2026-12-02-night']);
      expect(timelapseFrames(f, slot: 'night').length, 2);
      expect(timelapseFrames(f, from: '2026-12-02').length, 2);
    });
    test('streak', () {
      final all = [s('2026-12-10', 'morning'), s('2026-12-11', 'night'), s('2026-12-12', 'morning')];
      expect(selfieStreak(all, '2026-12-12'), 3);
      expect(selfieStreak(all, '2026-12-13'), 3);
      expect(selfieStreak(all, '2026-12-14'), 0);
    });
  });

  group('letters', () {
    final l = Letter(id: '1', writtenOn: '2026-12-12', opensOn: '2027-03-12', title: 't', body: 'b');
    test('sealed until the day', () {
      expect(l.sealed('2027-03-11'), isTrue);
      expect(l.ready('2027-03-12'), isTrue);
    });
    test('countdown', () {
      expect(letterCountdown(l, '2027-03-11'), 'Opens tomorrow');
      expect(letterCountdown(l, '2027-02-20'), 'Opens in 20 days');
      expect(letterCountdown(l, '2026-12-12'), 'Opens in 3 months');
      expect(letterCountdown(l, '2027-03-12'), 'Ready to open');
    });
  });

  group('gratitude jar', () {
    final notes = [JarNote(id: '1', date: '2026-12-11', text: 'new'), JarNote(id: '2', date: '2026-10-01', text: 'old')];
    test('prefers older memories', () {
      for (var i = 0; i < 5; i++) {
        expect(shakeJar(notes, '2026-12-12', i)!.text, 'old');
      }
    });
    test('empty jar', () => expect(shakeJar([], '2026-12-12', 1), isNull));
    test('low mood', () {
      expect(lowMoodNow(2, 5), isTrue);
      expect(lowMoodNow(null, 1), isTrue);
      expect(lowMoodNow(4, 1), isFalse);
      expect(lowMoodNow(null, null), isFalse);
    });
  });

  test('private store round trip', () async {
    final dir = await Directory.systemTemp.createTemp('vault');
    PrivateStore.rootOverride = dir;
    final v = item('Maa', VaultKind.person)..note = 'for her';
    await PrivateStore.write('vault', [v.toJson()]);
    final back = VaultItem.fromJson((await PrivateStore.read('vault')).single);
    expect(back.title, 'Maa');
    expect(back.note, 'for her');
    expect(back.kind, VaultKind.person);
    final src = File('${dir.path}/pic.jpg')..writeAsStringSync('x');
    final rel = await PrivateStore.keep(src.path, 'vault');
    expect(rel, startsWith('vault/'));
    expect(rel, endsWith('.jpg'));
    expect((await PrivateStore.file(rel)).existsSync(), isTrue);
    await PrivateStore.remove(rel);
    expect((await PrivateStore.file(rel)).existsSync(), isFalse);
    expect(await PrivateStore.read('missing'), isEmpty);
    await dir.delete(recursive: true);
  });
}
