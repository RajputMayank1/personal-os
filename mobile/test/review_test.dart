import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/review/review_calc.dart';
import 'package:selfstacker/features/study/study_screen.dart';

void main() {
  test('period stats: averages, habit rate, spending and wins', () {
    final entries = [
      DailyEntry('2026-12-01', {'mood': 4, 'went_well': 'Ran 5k'}),
      DailyEntry('2026-12-02', {'mood': 2}),
      DailyEntry('2026-11-20', {'mood': 1}),
    ];
    final s = periodStats(
      from: '2026-12-01',
      to: '2026-12-07',
      entries: entries,
      habits: [],
      logs: [],
      txns: [
        Txn(id: 't1', date: '2026-12-03', amount: 300, type: 'expense', category: 'Food', accountId: 'a'),
        Txn(id: 't2', date: '2026-11-03', amount: 999, type: 'expense', category: 'Food', accountId: 'a'),
      ],
      time: [],
    );
    expect(s.days, 7);
    expect(s.checkins, 2);
    expect(s.mood, 3);
    expect(s.spent, 300);
    expect(s.best!.date, '2026-12-01');
    expect(s.worst!.date, '2026-12-02');
    expect(s.wins.single.$2, 'Ran 5k');
  });

  test('study progress and subject parsing', () {
    expect(studyProgress([{'stage': 3}, {'stage': 0}]), 0.5);
    final subjects = parseSubjects('Physics: Motion, Waves\n\nMaths');
    expect(subjects.length, 2);
    expect(subjects.first['chapters'], ['Motion', 'Waves']);
    expect(subjects.last['chapters'], isEmpty);
  });
}
