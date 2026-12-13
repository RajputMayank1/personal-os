import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/coach/coach_adjust.dart';
import 'package:selfstacker/features/quicklog/parse.dart';
import 'package:selfstacker/features/voice/voice_text.dart';

const today = '2026-12-13'; // a Sunday

DailyEntry day(String date, {int? mood, int? stress, int? energy, String? bed, String? wake}) => DailyEntry(date, {
      'mood': ?mood,
      'stress': ?stress,
      'energy': ?energy,
      'bedtime': ?bed,
      'wake_time': ?wake,
    });

Habit habit(String id, {String kind = 'build'}) => Habit(id: id, name: 'Habit $id', kind: kind, startDate: '2026-01-01');

void main() {
  group('a rough week', () {
    final goals = const Goals(sleepMin: 480);

    test('low mood and short sleep make a rough week, and the worst leads', () {
      final entries = {
        for (var i = 0; i < 6; i++) addDays(today, -i): day(addDays(today, -i), mood: 2, stress: 3, bed: '01:30', wake: '06:30'),
      };
      final s = weekStrain(today: today, entries: entries, goals: goals, habits: const [], logs: const {});
      expect(s.rough, isTrue);
      expect(s.lead, 'sleep'); // 3 h short beats mood 2 of 5
      expect(s.reasons, contains('Your mood averaged 2 out of 5'));
      expect(s.facts['sleep_avg_min'], 300);
    });

    test('one thing off is not a rough week, and neither is not logging', () {
      final okay = {for (var i = 0; i < 5; i++) addDays(today, -i): day(addDays(today, -i), mood: 4, stress: 4)};
      expect(weekStrain(today: today, entries: okay, goals: goals, habits: const [], logs: const {}).rough, isFalse);
      final quiet = {today: day(today, mood: 1)};
      expect(weekStrain(today: today, entries: quiet, goals: goals, habits: const [], logs: const {}).rough, isFalse);
    });

    test('very low mood on its own counts', () {
      final low = {for (var i = 0; i < 3; i++) addDays(today, -i): day(addDays(today, -i), mood: 2, stress: 2)}..[today] = day(today, mood: 1);
      expect(weekStrain(today: today, entries: low, goals: goals, habits: const [], logs: const {}).rough, isTrue);
    });

    test('habits falling away is a sign', () {
      final h = [habit('a'), habit('b')];
      final logs = <String, String>{
        for (var i = 7; i <= 13; i++) ...{'a|${addDays(today, -i)}': 'done', 'b|${addDays(today, -i)}': 'done'},
        'a|${addDays(today, -1)}': 'done',
      };
      final entries = {for (var i = 0; i < 4; i++) addDays(today, -i): day(addDays(today, -i), mood: 3, stress: 4)};
      final s = weekStrain(today: today, entries: entries, goals: goals, habits: h, logs: logs);
      expect(s.facts['habit_rate'], 8);
      expect(s.facts['habit_rate_before'], 100);
      expect(s.rough, isTrue);
      expect(s.reasons.any((r) => r.startsWith('Habits fell from 100% to 8%')), isTrue);
    });
  });

  group('lightening a day', () {
    final strain = WeekStrain(rough: true, reasons: ['Your stress averaged 4.2 out of 5', 'You slept 1.5 h a night less than your goal'], facts: const {}, lead: 'stress');
    const tomorrow = '2026-12-14'; // Monday

    test('keeps the most important task, moves the rest two a day, rests all but the two steadiest habits', () {
      final tasks = [
        Task(id: 't1', title: 'Tidy inbox', done: false, focusDate: tomorrow, priority: 3),
        Task(id: 't2', title: 'Send report', done: false, dueDate: tomorrow, priority: 1),
        Task(id: 't3', title: 'Call plumber', done: false, focusDate: tomorrow),
        Task(id: 't4', title: 'Book dentist', done: false, dueDate: tomorrow, priority: 2),
        Task(id: 't5', title: 'Water plants', done: false, dueDate: tomorrow, repeat: 'daily'),
        Task(id: 't6', title: 'Read paper', done: false, focusDate: tomorrow, priority: 4),
      ];
      final habits = [habit('a'), habit('b'), habit('c'), habit('q', kind: 'quit')];
      final logs = {
        for (var i = 1; i <= 14; i++) ...{'a|${addDays(today, -i + 1)}': 'done', if (i.isEven) 'c|${addDays(today, -i + 1)}': 'done'},
      };
      final a = lightenDay(day: tomorrow, strain: strain, tasks: tasks, habits: habits, logs: logs, today: today)!;
      final moves = a.changes.where((c) => c.kind == 'move').toList();
      expect(moves.map((c) => c.id), ['t4', 't3', 't1', 't6']); // t2 kept, t5 repeats
      expect(moves.map((c) => c.toDate), ['2026-12-15', '2026-12-15', '2026-12-16', '2026-12-16']);
      expect(moves.first.field, 'due_date');
      expect(moves[1].field, 'focus_date');
      expect(a.changes.where((c) => c.kind == 'rest').map((c) => c.id), ['b']); // a and c are steadier; quit habits stay
      expect(a.changes.last.kind, 'add');
      expect(a.changes.last.title, '20-minute walk outside, no phone');
      expect(a.message, contains('You keep “Send report”'));
      expect(a.headline, contains('tomorrow'));
    });

    test('nothing to do when the day is already light', () {
      final tasks = [Task(id: 't1', title: 'One thing', done: false, focusDate: tomorrow)];
      expect(lightenDay(day: tomorrow, strain: strain, tasks: tasks, habits: [habit('a'), habit('b')], logs: const {}, today: today), isNull);
    });

    test('the AI answer is checked against the real tasks and habits', () {
      final tasks = [
        Task(id: 't1', title: 'Report', done: false, focusDate: tomorrow),
        Task(id: 't2', title: 'Plants', done: false, dueDate: tomorrow, repeat: 'daily'),
      ];
      final a = adjustFromJson({
        'headline': 'Easy Monday',
        'message': 'Rest up.',
        'moves': [
          {'task_id': 't1', 'days_later': 2, 'why': 'Can wait'},
          {'task_id': 't2', 'days_later': 1, 'why': 'repeats'},
          {'task_id': 'nope', 'days_later': 1},
          {'task_id': 't1', 'days_later': 9},
        ],
        'rests': [
          {'habit_id': 'a', 'why': 'Short streak'},
          {'habit_id': 'zz'},
        ],
        'add_task': 'Early night',
      }, day: tomorrow, tasks: tasks, habits: [habit('a')])!;
      expect(a.byAi, isTrue);
      expect(a.changes.map((c) => '${c.kind}:${c.id ?? c.title}:${c.toDate ?? ''}'), ['move:t1:2026-12-16', 'rest:a:', 'add:Early night:']);
    });

    test('applied changes survive a round trip for undo', () {
      final c = PlanChange.add(title: 'Walk', date: tomorrow)..savedId = 'new1';
      final back = PlanChange.fromJson(c.toJson())!;
      expect(back.kind, 'add');
      expect(back.savedId, 'new1');
      final m = PlanChange.fromJson(PlanChange.move(id: 't1', title: 'X', from: tomorrow, to: '2026-12-16', field: 'focus_date').toJson())!;
      expect((m.date, m.toDate, m.field), (tomorrow, '2026-12-16', 'focus_date'));
    });

    test('mornings lighten today, afternoons tomorrow', () {
      expect(adjustDay(DateTime(2026, 12, 13, 9), today), today);
      expect(adjustDay(DateTime(2026, 12, 13, 18), today), tomorrow);
    });
  });

  group('voice notes', () {
    test('pieces from the recognizer become sentences', () {
      expect(joinSpoken(['felt pretty tired today', '  ', 'spent 300 on lunch.']), 'Felt pretty tired today. Spent 300 on lunch.');
    });

    test("the app's own reader finds tomorrow's tasks in how people talk", () {
      final text = spokenForReader('Spent 300 on lunch. Tomorrow I need to call the bank. I have to pay rent');
      final p = markTomorrow(parseLog(text));
      final tasks = p.items.where((i) => i.kind == 'task').toList();
      expect(tasks.map((t) => (t.text, t.tomorrow)), [('Call the bank', true), ('Pay rent', false)]);
      expect(p.items.where((i) => i.kind == 'expense').single.amount, 300);
      expect(tasks.first.label, 'Task for tomorrow · Call the bank');
    });

    test("the AI's tomorrow flag is read", () {
      final p = parsedFromJson({
        'items': [
          {'kind': 'task', 'title': 'Call the bank', 'tomorrow': true, 'source': 'tomorrow call the bank'},
          {'kind': 'mood', 'value': 2, 'source': 'rough day'},
        ],
      });
      expect(p.items.first.tomorrow, isTrue);
      expect(p.items.last.tomorrow, isFalse);
    });
  });
}
