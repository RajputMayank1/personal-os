import '../../core/dates.dart';
import '../../data/models.dart';

/// Life score, ported from src/lib/calc/life-score.ts: six areas scored 0–1
/// against your own goals; the score is the average of the areas you track,
/// so an area you don't use never counts against you.
const pillars = <(String, String, String)>[
  ('mind', '🧠', 'Mind'),
  ('sleep', '😴', 'Sleep'),
  ('body', '🏃', 'Body'),
  ('habits', '✅', 'Habits'),
  ('focus', '🎯', 'Focus'),
  ('money', '💰', 'Money'),
];

double _clamp(double n) => n < 0 ? 0 : (n > 1 ? 1 : n);

double? _avg(Iterable<double?> xs) {
  final v = xs.whereType<double>().toList();
  return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
}

double? mindDay(int? mood, int? energy, int? stress) =>
    _avg([mood == null ? null : (mood - 1) / 4, energy == null ? null : (energy - 1) / 4, stress == null ? null : (5 - stress) / 4]);

double? sleepDay(int? minutes, int? quality, int goalMin) {
  if (minutes == null && quality == null) return null;
  double? dur;
  if (minutes != null && goalMin > 0) {
    final r = minutes / goalMin;
    dur = r >= 1 ? _clamp(1 - (minutes - goalMin - 120).clamp(0, 9999) / 240) : _clamp((r - 0.5) / 0.5);
  }
  final q = quality == null ? null : (quality - 1) / 4;
  if (dur == null) return q;
  if (q == null) return dur;
  return 0.7 * dur + 0.3 * q;
}

double? bodyDay(int? steps, int? water, Goals g) =>
    _avg([steps == null || g.steps <= 0 ? null : _clamp(steps / g.steps), water == null || g.waterMl <= 0 ? null : _clamp(water / g.waterMl)]);

double moneyScore(num spent, num allowance) {
  if (allowance <= 0) return spent > 0 ? 0 : 1;
  final r = spent / allowance;
  return r <= 1 ? 1 : _clamp(1 - (r - 1));
}

class WeekScore {
  WeekScore(this.start, this.end, this.pillars);
  final String start, end;
  final Map<String, double?> pillars; // 0–1 or null when not tracked

  /// 0–100, or null with fewer than two areas tracked.
  int? get score {
    final v = pillars.values.whereType<double>().toList();
    return v.length < 2 ? null : (v.reduce((a, b) => a + b) / v.length * 100).round();
  }
}

WeekScore weekScore({
  required String start,
  required String end,
  required Map<String, DailyEntry> entries,
  required Goals goals,
  required List<Habit> habits,
  required Set<String> doneLogs, // habitId|date
  required Map<String, int> deepByDay,
  required Map<String, num> spendByDay,
  num? monthlyBudget,
}) {
  final mind = <double?>[], sleep = <double?>[], body = <double?>[];
  var due = 0, hit = 0, deep = 0;
  num spent = 0;
  for (var d = start; d.compareTo(end) <= 0; d = addDays(d, 1)) {
    final e = entries[d];
    if (e != null) {
      mind.add(mindDay(e.rating('mood'), e.rating('energy'), e.rating('stress')));
      sleep.add(sleepDay(e.sleepMin, e.rating('sleep_quality'), goals.sleepMin));
      body.add(bodyDay(e.steps, e.waterMl, goals));
    }
    for (final h in habits) {
      if (!h.isDue(d, weekdayBit(d))) continue;
      due++;
      if (doneLogs.contains('${h.id}|$d')) hit++;
    }
    deep += deepByDay[d] ?? 0;
    spent += spendByDay[d] ?? 0;
  }
  final days = parseIso(end).difference(parseIso(start)).inDays + 1;
  return WeekScore(start, end, {
    'mind': _avg(mind),
    'sleep': _avg(sleep),
    'body': _avg(body),
    'habits': due == 0 ? null : hit / due,
    'focus': deepByDay.isEmpty || goals.deepWorkMin <= 0 ? null : _clamp(deep / (goals.deepWorkMin * days * 5 / 7)),
    'money': monthlyBudget == null || monthlyBudget <= 0 ? null : moneyScore(spent, monthlyBudget * days / 30.44),
  });
}

/// A short, concrete suggestion for an area that's behind.
String suggestion(String pillar, Goals g) => switch (pillar) {
      'mind' => 'Write one win every evening. Noticing what went right lifts the next day more than you\'d think.',
      'sleep' => 'Pick a fixed bedtime that gets you ${(g.sleepMin / 60).toStringAsFixed(1)} h and set a wind-down reminder 30 minutes before it.',
      'body' => 'Take a 20-minute walk after lunch. That alone is about 2,500 steps toward your ${g.steps}.',
      'habits' => 'Make your hardest habit smaller this week, then keep the streak. Showing up beats doing a lot.',
      'focus' => 'Block ${g.deepWorkMin} minutes before noon for one thing, phone in another room.',
      'money' => 'Look at your top category from last week and set a weekly cap for it.',
      _ => '',
    };
