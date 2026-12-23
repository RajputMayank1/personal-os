import 'dart:math' as math;

import '../../core/dates.dart';
import '../../data/models.dart';

/// How far back "your usual" looks, and how many days it needs to mean anything.
const baselineDays = 60;
const baselineMin = 7;

/// One thing readiness is made of: today's value against your usual.
class ReadinessFactor {
  const ReadinessFactor(this.id, this.label, this.value, this.usual, this.z);
  final String id;
  final String label;
  final num value;
  final double usual;

  /// Standard deviations from your usual, −2 to 2, positive is better for you.
  final double z;

  double get diff => value - usual;
}

/// How ready you are today, 0–100, against your own last 60 days. 50 is a
/// typical day for you, so it says nothing about anyone else. Made only from
/// what's logged: sleep, sleep quality, energy, stress and mood.
class Readiness {
  const Readiness({this.score, this.factors = const [], required this.baseline, required this.logged});

  /// Null until there's a usual to compare with and something logged today.
  final int? score;
  final List<ReadinessFactor> factors;

  /// Days before today with sleep or a check-in.
  final int baseline;

  /// Whether today has any sleep or check-in ratings.
  final bool logged;

  /// "Recovery is ...".
  String get word => switch (score ?? 50) {
        >= 70 => 'strong',
        >= 40 => 'on track',
        >= 25 => 'a little low',
        _ => 'low',
      };

  static const _parts = <(String, String, double, bool, double)>[
    // id, label, weight, higher is better, smallest spread to count as normal
    ('sleep', 'Sleep', 0.4, true, 30),
    ('sleep_quality', 'Sleep quality', 0.2, true, 0.5),
    ('energy', 'Energy', 0.2, true, 0.5),
    ('stress', 'Stress', 0.1, false, 0.5),
    ('mood', 'Mood', 0.1, true, 0.5),
  ];

  static num? _read(DailyEntry e, String id) => id == 'sleep' ? e.sleepMin : e.rating(id);

  static Readiness from(Map<String, DailyEntry> entries, String today) {
    final now = entries[today];
    final from = addDays(today, -baselineDays);
    final before = [
      for (final e in entries.values)
        if (e.date.compareTo(from) >= 0 && e.date.compareTo(today) < 0) e,
    ];
    final factors = <ReadinessFactor>[];
    var sum = 0.0, weights = 0.0;
    var logged = false;
    for (final (id, label, weight, up, floor) in _parts) {
      final v = now == null ? null : _read(now, id);
      if (v == null) continue;
      logged = true;
      final past = [for (final e in before) ?_read(e, id)];
      if (past.length < baselineMin) continue;
      final mean = past.reduce((a, b) => a + b) / past.length;
      final sd = math.sqrt(past.fold<double>(0, (s, x) => s + (x - mean) * (x - mean)) / (past.length - 1));
      final z = ((v - mean) / math.max(sd, floor) * (up ? 1 : -1)).clamp(-2.0, 2.0);
      factors.add(ReadinessFactor(id, label, v, mean, z));
      sum += z * weight;
      weights += weight;
    }
    return Readiness(
      score: weights == 0 ? null : (50 + 25 * sum / weights).round().clamp(0, 100),
      factors: factors,
      baseline: before.where((e) => _parts.any((p) => _read(e, p.$1) != null)).length,
      logged: logged,
    );
  }
}

/// The score for each of the last [days] days, null where there wasn't enough
/// logged. Each day is judged against the 60 days before it.
List<int?> readinessTrend(Map<String, DailyEntry> entries, String today, {int days = 14}) =>
    [for (var i = days - 1; i >= 0; i--) Readiness.from(entries, addDays(today, -i)).score];

/// One suggestion for today, from what is furthest from your usual. A nudge
/// drawn from your own logs, not health advice.
String? suggestionFor(Readiness r) {
  if (r.score == null) return null;
  final by = [...r.factors]..sort((a, b) => a.z.compareTo(b.z));
  final low = by.first, high = by.last;
  if (low.z <= -0.5) {
    return switch (low.id) {
      'sleep' => 'Short on sleep by ${spanLabel(low.diff.abs())}. Do the hard thing early and aim for an earlier night.',
      'sleep_quality' => 'A restless night. Keep today lighter and wind down a little sooner.',
      'energy' => 'Energy is under your usual. A walk and water first, then one task at a time.',
      'stress' => 'Stress is above your usual. Pick the one thing that matters and let the rest wait.',
      _ => 'Mood is under your usual. Something small and kind to yourself counts today.',
    };
  }
  if (high.z >= 0.5) {
    return switch (high.id) {
      'sleep' || 'sleep_quality' => 'You slept better than usual. A good day for the hardest thing on your list.',
      'energy' => 'Energy is above your usual. Spend it on deep work before it goes.',
      'stress' => 'Calmer than usual. A good day to start something you have been putting off.',
      _ => 'Mood is above your usual. Notice what helped and write it down tonight.',
    };
  }
  return 'A typical day for you. Keep to the plan and it will do its work.';
}

/// One line of today's plan.
class PlanItem {
  const PlanItem(this.title, {this.time, this.done = false, this.taskId, this.checkin = false, this.overdue = false});
  final String title;
  final String? time; // HH:MM
  final bool done;
  final String? taskId;
  final bool checkin;
  final bool overdue;
}

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Today in order: when you woke, focus sessions, timed tasks, then what has
/// no time (top 3, due and overdue), and the check-in last.
List<PlanItem> planFor({required String today, required DailyEntry entry, required List<Task> tasks, required List<TimeEntry> focus}) {
  final seen = <String>{};
  final timed = <PlanItem>[], loose = <PlanItem>[];
  final wake = entry.text('wake_time');
  if (wake != null) timed.add(PlanItem('Woke up', time: wake.substring(0, 5), done: true));
  for (final f in focus) {
    if (isoDate(f.startedAt) != today) continue;
    timed.add(PlanItem(f.endedAt == null ? '${f.label} · running' : '${f.label} · ${spanLabel(f.minutes)}', time: _hm(f.startedAt), done: f.endedAt != null));
  }
  for (final t in tasks) {
    final due = t.dueDate;
    if (t.focusDate != today && (due == null || due.compareTo(today) > 0)) continue;
    if (!seen.add(t.id)) continue;
    final overdue = !t.done && due != null && due.compareTo(today) < 0;
    final item = PlanItem(t.title, time: due == today ? t.dueTime : null, done: t.done, taskId: t.id, overdue: overdue);
    (item.time == null ? loose : timed).add(item);
  }
  timed.sort((a, b) => a.time!.compareTo(b.time!));
  return [...timed, ...loose, PlanItem('Check in', done: entry.hasCheckin, checkin: true)];
}

/// What to do next: the first timed thing still ahead, else the first thing not done.
int? nextInPlan(List<PlanItem> plan, String now) {
  final ahead = plan.indexWhere((x) => !x.done && x.time != null && x.time!.compareTo(now) >= 0);
  if (ahead >= 0) return ahead;
  final any = plan.indexWhere((x) => !x.done);
  return any < 0 ? null : any;
}

/// Habits done and due on a day. "3 times a week" habits only count once done,
/// and paused or frozen days don't count at all, as elsewhere in the app.
(int, int) habitsOn(String date, List<Habit> habits, Map<String, String> status) {
  var done = 0, due = 0;
  for (final h in habits) {
    if (!h.isDue(date, weekdayBit(date))) continue;
    final s = status['${h.id}|$date'];
    if (s == 'pause' || s == 'freeze') continue;
    if (s == 'done') {
      done++;
      due++;
    } else if (h.perWeek == null) {
      due++;
    }
  }
  return (done, due);
}

/// The month's spending: the running total by day, and what's left a day.
class MonthMoney {
  const MonthMoney({required this.running, required this.daysInMonth, this.limit});
  final List<double> running;
  final int daysInMonth;
  final num? limit;

  double get spent => running.isEmpty ? 0 : running.last;
  num? get left => limit == null ? null : limit! - spent;

  /// What you can spend each day, today included, and stay in budget.
  double? get perDay => left == null ? null : left! / (daysInMonth - running.length + 1);

  static MonthMoney from(List<Txn> txns, String today, num? limit) {
    final d = parseIso(today);
    final byDay = List.filled(d.day, 0.0);
    for (final t in txns) {
      if (t.type != 'expense' || t.date.substring(0, 7) != today.substring(0, 7) || t.date.compareTo(today) > 0) continue;
      byDay[parseIso(t.date).day - 1] += t.amount.toDouble();
    }
    var sum = 0.0;
    return MonthMoney(running: [for (final x in byDay) sum += x], daysInMonth: DateTime.utc(d.year, d.month + 1, 0).day, limit: limit != null && limit > 0 ? limit : null);
  }
}

/// The nearest dated goal or exam still ahead.
class Countdown {
  const Countdown(this.title, this.date, this.days, {this.progress, this.exam = false});
  final String title;
  final String date;
  final int days;
  final double? progress;
  final bool exam;
}

Countdown? nearest(Iterable<Countdown> all) {
  final ahead = all.where((c) => c.days >= 0).toList()..sort((a, b) => a.days.compareTo(b.days));
  return ahead.firstOrNull;
}

/// "45m", "7h", "7h 15m".
String spanLabel(num minutes) {
  final m = minutes.round();
  return m < 60 ? '${m}m' : m % 60 == 0 ? '${m ~/ 60}h' : '${m ~/ 60}h ${m % 60}m';
}
