import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/capture/capture_parse.dart';
import 'package:selfstacker/features/quicklog/parse.dart';

// The same cases as src/lib/capture/parse.test.ts. 2026-12-04 is a Friday.
const today = '2026-12-04';
const ctx = CaptureContext(today: today, habits: [HabitRef('h1', 'Meditate', 'build')], projects: [('p1', 'Website')]);
Capture cap(String s) => parseCapture(s, ctx)!;
TaskCapture task(String s) => cap(s) as TaskCapture;
MoneyCapture money(String s) => cap(s) as MoneyCapture;

void main() {
  test('the examples', () {
    final m = money('Spend 450 coffee #food');
    expect([m.type, m.amount, m.category, m.description, m.tags, m.date], ['expense', 450, 'Food', 'Coffee', <String>[], today]);
    final t = task('Submit report tomorrow 5pm !high');
    expect([t.title, t.dueDate, t.dueTime, t.priority, t.repeat, t.projectId], ['Submit report', '2026-12-05', '17:00', 1, null, null]);
  });

  test('money', () {
    final a = money('spent 1,200 on dinner #goa-trip');
    expect([a.amount, a.category, a.tags], [1200, 'Food', ['goa-trip']]);
    expect(money('paid 300 for parking #bills').category, 'Bills');
    final i = money('received 25000 salary');
    expect([i.type, i.amount, i.category], ['income', 25000, 'Salary']);
    final j = money('earned 5k from client #professional');
    expect([j.amount, j.category, j.tags], [5000, 'Professional', <String>[]]);
    expect(money('spent 200 on lunch yesterday').date, '2026-12-03');
    final c = money('coffee 120 #work');
    expect([c.amount, c.category, c.tags], [120, 'Food', ['work']]);
  });

  test('tasks', () {
    final a = task('Call the bank');
    expect([a.title, a.dueDate, a.priority], ['Call the bank', null, 2]);
    expect(task('todo: buy a charger').title, 'Buy a charger');
    final f = task('fix footer #website !!');
    expect([f.title, f.projectId, f.project, f.tags, f.priority], ['Fix footer', 'p1', 'Website', <String>[], 1]);
    final d = task('dentist mon 10:30');
    expect([d.dueDate, d.dueTime, d.title], ['2026-12-07', '10:30', 'Dentist']);
    expect(task('plan trip next week').dueDate, '2026-12-07');
    expect([task('call mom on friday').dueDate, task('call mom on friday').title], ['2026-12-11', 'Call mom']);
    expect(task('review next friday').dueDate, '2026-12-11');
    expect([task('pay rent 12 dec').dueDate, task('pay rent 12 dec').title], ['2026-12-12', 'Pay rent']);
    expect(task('tax filing jan 5').dueDate, '2027-01-05');
    expect(task('renew passport 15/1').dueDate, '2027-01-15');
    expect(task('send invoice in 3 days').dueDate, '2026-12-07');
    final s = task('standup at 9');
    expect([s.dueDate, s.dueTime, s.title], [today, '09:00', 'Standup']);
    expect(task('gym at 6').dueTime, '18:00');
    final w = task('water plants every day');
    expect([w.repeat, w.dueDate, w.title], ['daily', today, 'Water plants']);
    final ts = task('team sync every monday 11am');
    expect([ts.repeat, ts.dueDate, ts.dueTime, ts.title], ['weekly', '2026-12-07', '11:00', 'Team sync']);
    final cc = task('pay credit card monthly !high');
    expect([cc.repeat, cc.priority], ['monthly', 1]);
    expect(takePriority('x !low').priority, 3);
    expect(takePriority('x p1').priority, 1);
    expect(takePriority('x !someday').priority, 4);
    expect(takePriority('wow!').priority, null);
  });

  test('notes and logs', () {
    final n = cap('note: gift ideas for Riya #ideas') as NoteCapture;
    expect([n.title, n.body, n.labels], [null, 'gift ideas for Riya', ['ideas']]);
    final l = cap('ran 5k, slept 11 to 6 and meditated') as LogCapture;
    expect(l.items.map((i) => i.kind).toList(), ['workout', 'sleep', 'habit']);
    expect(parseCapture(' a ', ctx), null);
  });

  test('pieces', () {
    final t = takeTags('a #One b #two, #one');
    expect([t.rest, t.tags], ['a b ,', ['one', 'two']]);
    expect(takeTags('issue#5 stays').tags, <String>[]);
    expect(takeTime('x 12am').time, '00:00');
    expect(takeTime('x 12:30pm').time, '12:30');
    expect(takeTime('x 25:00').time, null);
    expect(takeTime('read 20 pages').time, null);
    expect(takeDate('x 31 feb', today).date, null);
    expect(takeDate('x 2027-03-01', today).date, '2027-03-01');
    final w = takeDate('x weekdays', today);
    expect([w.repeat, w.rest], ['weekdays', 'x']);
    expect(describeCapture(cap('Submit report tomorrow 5pm !high'), (n) => '$n', today), 'Task: Submit report · due tomorrow at 17:00 · high priority');
    expect(describeCapture(cap('Call the bank'), (n) => '$n', today), 'Task: Call the bank · to your inbox');
    expect(describeCapture(cap('Spend 450 coffee #food'), (n) => '₹${n.round()}', today), 'Spent ₹450 · Food · Coffee');
  });
}
