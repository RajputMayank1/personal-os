import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/coach/coach_calc.dart';

void main() {
  test('area scores match the web formulas', () {
    expect(mindDay(5, 5, 1), 1);
    expect(mindDay(1, null, 5), 0);
    expect(sleepDay(480, null, 480), 1);
    expect(sleepDay(240, null, 480), 0);
    expect(moneyScore(100, 100), 1);
    expect(moneyScore(200, 100), 0);
  });

  test('week score averages tracked areas only', () {
    final w = weekScore(
      start: '2026-12-01',
      end: '2026-12-07',
      entries: {'2026-12-02': DailyEntry('2026-12-02', {'mood': 5, 'energy': 5, 'stress': 1, 'steps': 8000, 'water_ml': 2500})},
      goals: const Goals(),
      habits: [],
      doneLogs: {},
      deepByDay: {},
      spendByDay: {},
    );
    expect(w.pillars['mind'], 1);
    expect(w.pillars['body'], 1);
    expect(w.pillars['habits'], isNull);
    expect(w.score, 100);
  });
}
