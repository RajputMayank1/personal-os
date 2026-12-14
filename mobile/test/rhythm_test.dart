import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/rhythm/rhythm_calc.dart';

void main() {
  const today = '2026-12-14'; // a Monday

  test('splits the last 7 days from the week before and counts kinds', () {
    final r = Rhythm.from([
      const RhythmEvent(RhythmKind.habit, '2026-12-14'),
      const RhythmEvent(RhythmKind.habit, '2026-12-14'),
      const RhythmEvent(RhythmKind.checkin, '2026-12-08'),
      const RhythmEvent(RhythmKind.money, '2026-12-07'), // the week before
      const RhythmEvent(RhythmKind.focus, '2026-11-30'), // too old for either week
    ], today);
    expect(r.days.first, '2026-12-08');
    expect(r.thisWeek, [1, 0, 0, 0, 0, 0, 2]);
    expect(r.lastWeek.last, 1);
    expect(r.total, 3);
    expect(r.deltaPct, 200);
    expect(r.byKind[RhythmKind.habit], 2);
    expect(r.lastByKind[RhythmKind.money], 1);
    expect(r.bestDay, 'Monday');
  });

  test('no change is reported as new when last week was empty', () {
    final r = Rhythm.from([const RhythmEvent(RhythmKind.habit, today)], today);
    expect(r.deltaPct, isNull);
  });

  test('finds the busiest two-hour block of the week', () {
    final r = Rhythm.from([
      for (var i = 0; i < 3; i++) RhythmEvent(RhythmKind.focus, '2026-12-09', DateTime(2026, 12, 9, 14, 10 * i)),
      RhythmEvent(RhythmKind.habit, '2026-12-10', DateTime(2026, 12, 10, 7)),
    ], today);
    expect(r.hours[3][14], 3);
    expect(r.peak, 'Wednesdays, 2–4 pm');
  });

  test('an empty month has no best day or peak', () {
    final r = Rhythm.from(const [], today);
    expect(r.bestDay, isNull);
    expect(r.peak, isNull);
  });
}
