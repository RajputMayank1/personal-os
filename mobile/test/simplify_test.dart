import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/core/focus.dart';
import 'package:selfstacker/core/home_widgets.dart';
import 'package:selfstacker/core/prefs.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/habits/habits_store.dart';
import 'package:selfstacker/features/money/money_store.dart';
import 'package:selfstacker/features/shell/log_screen.dart';
import 'package:selfstacker/features/shell/me_screen.dart';

void main() {
  group('focus areas', () {
    final all = {for (final m in modules) m.$1};

    test('money only keeps money and insights', () {
      expect(all.difference(hiddenForFocus({'money'})), {'money', 'insights'});
    });

    test('study and fitness turn on their related areas', () {
      expect(all.difference(hiddenForFocus({'study', 'fitness'})), {'study', 'focus', 'learn', 'health', 'food', 'insights'});
    });

    test('every area a focus turns on is a real area', () {
      for (final f in focusAreas) {
        expect(all.containsAll(f.modules), isTrue, reason: f.id);
      }
    });

    test('picking everything shows every area', () {
      final hidden = hiddenForFocus({for (final f in focusAreas) f.id});
      expect(hidden, isEmpty);
    });

    test('each pick adds to the home page', () {
      final (c0, s0) = homeFor({});
      final (c1, s1) = homeFor({'money'});
      final (c2, s2) = homeFor({'money', 'fitness'});
      expect(c0, baseCards);
      expect(s0, isEmpty);
      expect(c1.length + s1.length, greaterThan(c0.length + s0.length));
      expect(c2.length + s2.length, greaterThan(c1.length + s1.length));
      expect(s2, containsAll(['Money', 'Health', 'Food']));
    });

    test("the picker's promises match the home page's spaces", () {
      for (final f in focusAreas) {
        Prefs.hidden.value = hiddenForFocus({f.id});
        final home = homeSpaces(MoneyStore());
        expect([for (final s in home) if (s.id != null) s.title], unorderedEquals(f.spaces), reason: f.id);
        expect(home.where((s) => s.id == null).length, baseSpaces, reason: f.id);
      }
      Prefs.hidden.value = {};
    });
  });

  test('Log tab drops habits and money when switched off; tasks always stay', () {
    expect(logSections({}).map((s) => s.$1), ['habits', 'money', 'tasks']);
    expect(logSections({'habits', 'money'}).map((s) => s.$1), ['tasks']);
  });

  test('widget snapshot puts habits still to do first and adds up today', () {
    Prefs.hidden.value = {};
    final t = todayIso();
    final habits = HabitsStore()
      ..today = t
      ..loading = false
      ..habits = [
        Habit(id: 'a', name: 'Read', emoji: '📚', startDate: '2026-01-01'),
        Habit(id: 'b', name: 'Walk', emoji: '🚶', startDate: '2026-01-01'),
      ]
      ..logs = {
        'a': {t: HabitLog(habitId: 'a', date: t, status: 'done')},
      };
    final money = MoneyStore()
      ..loading = false
      ..currency = 'INR'
      ..budgets = [Budget(id: 'x', limit: 1000)]
      ..txns = [
        Txn(id: '1', date: t, amount: 120, type: 'expense', accountId: 'c'),
        Txn(id: '2', date: t, amount: 500, type: 'income', accountId: 'c'),
      ];
    final s = HomeWidgets.snapshot(habits: habits, money: money, mood: 4);
    expect(s['date'], t);
    expect(s['habits_total'], 2);
    expect(s['habits_done'], 1);
    expect(s['habit_0_id'], 'b');
    expect(s['habit_0_done'], false);
    expect(s['habit_1_id'], 'a');
    expect(s['habit_1_done'], true);
    expect(s['habit_2_id'], isNull);
    expect(s['money_ok'], true);
    expect('${s['money_today']}', contains('120'));
    expect('${s['money_sub']}', contains('left this month'));
    expect(s['mood'], 4);
  });
}
