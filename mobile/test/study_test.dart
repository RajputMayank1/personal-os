import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/study/study_lock.dart';

void main() {
  test('phases of a session with breaks', () {
    expect(phaseAt(0, 120, 50, 10).kind, 'focus');
    expect(phaseAt(0, 120, 50, 10).rounds, 2);
    expect(phaseAt(50 * 60 + 1, 120, 50, 10).kind, 'break');
    expect(phaseAt(60 * 60 + 1, 120, 50, 10).round, 2);
    expect(phaseAt(120 * 60.0, 120, 50, 10).kind, 'done');
    expect(phaseAt(100, 30, null, null).left, 30 * 60 - 100);
  });

  test('focus minutes leave breaks out', () {
    expect(focusMinutes(70, 120, 50, 10), 60);
    expect(focusMinutes(55, 120, 50, 10), 50);
    expect(focusMinutes(200, 120, 50, 10), 100);
    expect(focusMinutes(42.7, 60, null, null), 42);
  });

  test('clock text', () {
    expect(clockText(65), '01:05');
    expect(clockText(3725), '1:02:05');
  });
}
