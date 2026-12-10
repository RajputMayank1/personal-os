import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/coach/coach_plan_card.dart';
import 'package:selfstacker/features/food/food_ai.dart';
import 'package:selfstacker/features/quicklog/parse.dart';

void main() {
  test("reads the AI's quick log answer in the website's shape", () {
    final p = parsedFromJson({
      'items': [
        {'kind': 'expense', 'amount': 200, 'category': 'Food', 'description': 'lunch', 'source': 'spent 200 on lunch'},
        {'kind': 'water', 'ml': 500, 'source': '2 glasses'},
        {'kind': 'sleep', 'bedtime': '23:00', 'wake_time': '07:00', 'source': 'slept 11 to 7'},
        {'kind': 'habit', 'habitId': 'h1', 'name': 'Read', 'source': 'read'},
        {'kind': 'mood', 'source': 'no value'},
        {'kind': 'rocket', 'source': '?'},
      ],
      'unknown': ['hmm'],
    });
    expect(p.items.map((i) => i.kind), ['expense', 'water', 'sleep', 'habit']);
    expect(p.items.first.label, 'Spent ₹200 · Food · lunch');
    expect(p.items[2].wakeTime, '07:00');
    expect(p.items[3].habitId, 'h1');
    expect(p.unknown, ['hmm']);
  });

  test('the coach plan is for this Monday, or next Monday on a Sunday', () {
    expect(planWeek('2026-12-10'), '2026-12-07'); // Thursday
    expect(planWeek('2026-12-07'), '2026-12-07'); // Monday
    expect(planWeek('2026-12-13'), '2026-12-14'); // Sunday
  });

  test('barcode amounts scale from per 100 g as on the website', () {
    final n = forAmount({'calories': 380, 'protein_g': 11.2, 'carbs_g': 64, 'fat_g': 8.4}, 39);
    expect(n.calories, 148);
    expect(n.protein, 4.4);
    expect(n.carbs, 25.0);
    expect(n.fat, 3.3);
  });
}
