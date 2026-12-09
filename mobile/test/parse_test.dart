// The same cases as src/lib/quicklog/parse.test.ts, so both parsers agree.
import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/quicklog/parse.dart';

const habits = [HabitRef('read', 'Read 10 pages', 'build'), HabitRef('med', 'Meditate 5 minutes', 'build'), HabitRef('smoke', 'No smoking', 'quit')];
List<String> kinds(String s, [List<HabitRef> h = habits]) => parseLog(s, habits: h).items.map((i) => i.kind).toList();
LogItem one(String s) {
  final r = parseLog(s, habits: habits);
  expect(r.items, isNotEmpty, reason: s);
  return r.items.first;
}

void main() {
  test('splits a sentence into pieces', () {
    expect(clauses('ran 5k, felt great and spent 200 on lunch'), ['ran 5k', 'felt great', 'spent 200 on lunch']);
  });

  test('understands the example sentence', () {
    final r = parseLog('ran 5k, felt great, spent 200 on lunch');
    expect(r.items.map((i) => '${i.kind}|${i.text ?? ''}|${i.value ?? ''}|${i.amount?.toStringAsFixed(0) ?? ''}|${i.category ?? ''}').toList(),
        ['workout|Ran 5 km|||', 'mood||5||', 'expense|Lunch||200|Food']);
    expect(r.unknown, isEmpty);
  });

  for (final (s, amount, category) in [
    ('paid 1,500 for electricity bill', 1500, 'Bills'),
    ('uber 250', 250, 'Travel'),
    ('₹80 chai and samosa', 80, 'Food'),
    ('rs 2k shoes', 2000, 'Shopping'),
    ('petrol 500', 500, 'Fuel'),
    ('lunch pe 150 kharch kiye', 150, 'Food'),
    ('spent 300', 300, 'Other'),
  ]) {
    test('expense: $s', () {
      final i = one(s);
      expect([i.kind, i.amount, i.category], ['expense', amount, category]);
    });
  }

  test('income', () {
    final a = one('got salary 50000'), b = one('received 5k from client');
    expect([a.kind, a.amount, a.category], ['income', 50000, 'Salary']);
    expect([b.kind, b.amount, b.category], ['income', 5000, 'Professional']);
  });

  for (final (s, ml) in [('drank 3 glasses of water', 750), ('2 litres water', 2000), ('500 ml water', 500), ('a bottle of water', 500)]) {
    test('water: $s', () => expect([one(s).kind, one(s).value], ['water', ml]));
  }

  test('steps, weight, sleep', () {
    expect([one('walked 8,000 steps').kind, one('walked 8,000 steps').value], ['steps', 8000]);
    expect(one('10k steps').value, 10000);
    expect([one('weight 72.4').kind, one('weight 72.4').value], ['weight', 72.4]);
    expect(one('weighed 68 kg').value, 68);
    final s = one('slept 11:30 to 6:45');
    expect([s.kind, s.bedtime, s.wakeTime], ['sleep', '23:30', '06:45']);
    expect([one('slept at 1am').bedtime, one('slept at 1am').wakeTime], ['01:00', null]);
    final h = parseLog('slept 7.5 hours, woke up at 6:30').items.first;
    expect([h.bedtime, h.wakeTime], ['23:00', '06:30']);
    expect([one('woke up at 7').bedtime, one('woke up at 7').wakeTime], [null, '07:00']);
  });

  test('feelings', () {
    expect(kinds('feeling tired and stressed'), ['energy', 'stress']);
    expect(one('mood 3').value, 3);
    expect([one('today was a bad day').kind, one('today was a bad day').value], ['mood', 2]);
    expect(one('felt not good').value, 2);
  });

  test('habits, workouts, tasks and journal', () {
    expect(one('read 20 pages').habitId, 'read');
    expect(one('meditated').habitId, 'med');
    expect(one('no smoking today').habitId, 'smoke');
    expect(kinds('smoked 2'), isNot(contains('habit')));
    expect(one('went to the gym').kind, 'workout');
    expect([one('todo: call the bank').kind, one('todo: call the bank').text], ['task', 'Call the bank']);
    expect([one("grateful for mom's food").kind, one("grateful for mom's food").text], ['grateful', "Mom's food"]);
    expect([one('finished the report').kind, one('finished the report').text], ['win', 'Finished the report']);
  });

  test("doesn't mistake other numbers for money", () {
    expect(kinds('read 20 pages', []), isEmpty);
    expect(kinds('ran 5k'), ['workout']);
    expect(kinds('walked 30 minutes'), ['workout']);
  });

  test("keeps what it can't understand", () {
    final r = parseLog('met Priya, spent 200 on coffee');
    expect(r.unknown, ['met Priya']);
    expect(r.items, hasLength(1));
  });

  test('keeps the last value for once-a-day things', () {
    expect(parseLog('weight 70, weight 71').items.map((i) => i.value).toList(), [71]);
  });
}
