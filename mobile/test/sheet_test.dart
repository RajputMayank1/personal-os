import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/data/models.dart';
import 'package:selfstacker/features/habits/challenges.dart';
import 'package:selfstacker/features/habits/challenges_screen.dart';
import 'package:selfstacker/features/habits/sheet_calc.dart';

const webCode =
    'eyJ2IjoxLCJ0aXRsZSI6Ik1vcm5pbmcgc3RhY2sg4piA77iPIiwiYnkiOiJBc2hhIiwiY29scyI6W3sibiI6IkFyZWEiLCJ0Ijoic2VsZWN0IiwibyI6WyJIZWFsdGgiLCJNaW5kIl19XSwiaCI6W3sibiI6IldhbGsiLCJlIjoi8J-atiIsImsiOiJidWlsZCIsImQiOjEyNywiYyI6ImdyZWVuIiwidCI6Im1vcm5pbmciLCJnIjpbMzAsIm1pbiJdLCJwIjp7IjAiOiJIZWFsdGgifX0seyJuIjoiTm8gc3VnYXIiLCJlIjpudWxsLCJrIjoicXVpdCIsImQiOjYyLCJjIjpudWxsLCJ0IjoiYW55IiwiZyI6bnVsbH1dfQ';

void main() {
  test('reads a setup made on the web, from a code or a link', () {
    for (final input in [webCode, 'https://selfstacker.com/habits/import#$webCode']) {
      final s = decodeSetup(input)!;
      expect(s['title'], 'Morning stack ☀️');
      expect(s['by'], 'Asha');
      final h = s['h'] as List;
      expect(h.length, 2);
      expect(h[0]['g'], [30, 'min']);
      expect(h[0]['p'], {'0': 'Health'});
      expect((s['cols'] as List).first['o'], ['Health', 'Mind']);
    }
    expect(decodeSetup('not a code!'), isNull);
    expect(decodeSetup('eyJ2IjoyfQ'), isNull);
  });

  test('packs only choice and tick-box columns, and round-trips', () {
    final area = HabitProperty(id: 'p1', name: 'Area', type: 'select', options: ['Health', 'Mind']);
    final cue = HabitProperty(id: 'p2', name: 'Cue', type: 'text', options: []);
    final h = Habit(id: 'h', name: 'Walk', emoji: '🚶', startDate: '2026-01-01', color: 'green', goalValue: 30, goalUnit: 'min', props: {'p1': 'Health', 'p2': 'after coffee'});
    final s = buildSetup('Mine', null, [h], [area, cue]);
    expect((s['cols'] as List).length, 1);
    final back = decodeSetup(setupLink('https://x.y', s))!;
    expect((back['h'] as List).first['p'], {'0': 'Health'});
    expect((back['h'] as List).first['n'], 'Walk');
  });

  test('sheet days, cell cycle and options', () {
    expect(sheetDays('week', '2026-12-10'), ['2026-12-07', '2026-12-08', '2026-12-09', '2026-12-10', '2026-12-11', '2026-12-12', '2026-12-13']);
    expect(sheetDays('month', '2026-02-10').length, 28);
    expect(shiftAnchor('month', '2026-12-10', 1), '2027-01-01');
    expect([nextCellStatus(null), nextCellStatus('done'), nextCellStatus('skip'), nextCellStatus('freeze')], ['done', 'skip', null, 'done']);
    expect(splitOptions('Health, Work, , health\nMind'), ['Health', 'Work', 'Mind']);
  });

  test('challenge progress counts full days', () {
    final c = challenges.first;
    final h = Habit(id: 'a', name: 'x', startDate: '2026-12-01');
    final logs = {
      'a': {for (final d in ['2026-12-01', '2026-12-02']) d: HabitLog(habitId: 'a', date: d, status: 'done')},
    };
    final p = challengeProgress(c, '2026-12-01', [h], logs, '2026-12-04');
    expect(p.day, 4);
    expect(p.fullDays, 2);
    expect(p.days[2].state, 'missed');
    expect(p.days[3].state, 'today');
    expect(p.rate, 67);
  });
}
