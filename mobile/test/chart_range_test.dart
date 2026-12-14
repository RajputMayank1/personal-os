import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/insights/chart_range.dart';

void main() {
  test('weekly averages each week, counting back from the last day', () {
    final days = <num?>[for (var i = 1; i <= 10; i++) i];
    expect(weekly(days), [2, 7]);
  });

  test('a week with no values stays empty', () {
    expect(weekly(List<num?>.filled(7, null)), [null]);
  });

  test('a year is about 53 weekly bars, labelled by first day', () {
    final dates = [for (var i = 0; i < 14; i++) '2026-01-${(i + 1).toString().padLeft(2, '0')}'];
    expect(weekLabels(dates), ['1/1', '8/1']);
    expect(weekly(List<num?>.filled(365, 1)).length, 53);
  });
}
