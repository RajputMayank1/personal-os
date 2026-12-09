import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/habits/habit_calc.dart';
import 'package:selfstacker/features/tasks/task_calc.dart';

void main() {
  test('tasks fall into the right sections', () {
    const today = '2026-12-09';
    Task t(String id, {String? due, String? focus}) => Task(id: id, title: id, done: false, dueDate: due, focusDate: focus);
    final s = TaskSections([t('a', due: '2026-12-01'), t('b', due: today), t('c', focus: today), t('d', due: '2026-12-15'), t('e', due: '2027-01-30'), t('f')], today);
    expect(s.overdue.map((x) => x.id), ['a']);
    expect(s.today.map((x) => x.id), unorderedEquals(['b', 'c']));
    expect(s.next7.map((x) => x.id), ['d']);
    expect(s.later.map((x) => x.id), ['e']);
    expect(s.inbox.map((x) => x.id), ['f']);
  });

  test('sleep crosses midnight', () {
    expect(DailyEntry('2026-12-09', {'bedtime': '23:30', 'wake_time': '06:45'}).sleepMin, 435);
    expect(DailyEntry('2026-12-09', {'bedtime': '01:00', 'wake_time': '08:00'}).sleepMin, 420);
  });

  test('streak skips days that are not due and an open today', () {
    final h = Habit(id: 'h', name: 'Walk', days: 62, startDate: '2026-11-01'); // weekdays
    HabitLog l(String d) => HabitLog(habitId: 'h', date: d, status: 'done');
    // Wed 9 Dec open; Tue, Mon done; weekend not due; Fri done; Thu missed.
    final logs = {for (final d in ['2026-12-08', '2026-12-07', '2026-12-04']) d: l(d)};
    expect(currentStreak(h, logs, '2026-12-09'), 3);
  });
}
