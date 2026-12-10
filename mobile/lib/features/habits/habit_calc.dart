import '../../core/dates.dart';
import '../../data/models.dart';

/// Days that keep a streak going. A skip or a missed day breaks it.
const keepsStreak = {'done', 'freeze', 'pause'};

/// Current streak in due days, counting back from today (today only counts
/// once it's done, so an open day doesn't break the streak).
int currentStreak(Habit h, Map<String, HabitLog> logs, String today) {
  if (h.perWeek != null) return weeklyStreak(h, logs, today);
  var streak = 0;
  var d = today;
  for (var i = 0; i < 400; i++, d = addDays(d, -1)) {
    if (d.compareTo(h.startDate) < 0) break;
    if (!h.isDue(d, weekdayBit(d))) continue;
    final s = logs[d]?.status;
    if (s != null && keepsStreak.contains(s)) {
      if (s == 'done') streak++;
    } else if (d != today) {
      break;
    }
  }
  return streak;
}

/// Logs keyed by habit, then by date.
Map<String, Map<String, HabitLog>> indexLogs(List<HabitLog> logs) {
  final out = <String, Map<String, HabitLog>>{};
  for (final l in logs) {
    (out[l.habitId] ??= {})[l.date] = l;
  }
  return out;
}

String describeDays(int days, [int? perWeek]) {
  if (perWeek != null) return perWeek == 1 ? 'Once a week' : '$perWeek times a week';
  if (days == 127) return 'Every day';
  if (days == 62) return 'Weekdays';
  if (days == 65) return 'Weekends';
  return [1, 2, 3, 4, 5, 6, 0].where((d) => days & (1 << d) != 0).map((d) => weekdayShort[d]).join(', ');
}

const timeOfDayLabels = {'morning': 'Morning', 'afternoon': 'Afternoon', 'evening': 'Evening', 'any': 'Anytime'};
const timeOfDayOrder = ['morning', 'afternoon', 'evening', 'any'];

/// The Monday that starts a date's week.
String mondayOf(String d) => addDays(d, -((weekdayBit(d) + 6) % 7));

/// An "N times a week" habit's week: done days (freezes count), the target
/// (paused days lower it), and whether it's met.
({int done, int target, bool met}) weekProgress(Habit h, Map<String, HabitLog> logs, String monday) {
  var done = 0, paused = 0;
  for (var i = 0; i < 7; i++) {
    final s = logs[addDays(monday, i)]?.status;
    if (s == 'done' || s == 'freeze') done++;
    if (s == 'pause') paused++;
  }
  final target = ((h.perWeek ?? 7).clamp(0, 7 - paused)).toInt();
  return (done: done, target: target, met: done >= target);
}

/// Streak in weeks for an "N times a week" habit (this week counts once met).
int weeklyStreak(Habit h, Map<String, HabitLog> logs, String today) {
  final thisWeek = mondayOf(today);
  final first = mondayOf(h.startDate.compareTo(today) > 0 ? today : h.startDate);
  final cur = weekProgress(h, logs, thisWeek);
  var streak = cur.met && cur.target > 0 ? 1 : 0;
  for (var w = addDays(thisWeek, -7), i = 0; w.compareTo(first) >= 0 && i < 520; w = addDays(w, -7), i++) {
    final p = weekProgress(h, logs, w);
    if (p.target == 0) continue;
    if (!p.met) break;
    streak++;
  }
  return streak;
}

/// Best streak ever (days, or weeks for weekly habits).
int bestStreak(Habit h, Map<String, HabitLog> logs, String today) {
  var best = 0, run = 0;
  if (h.perWeek != null) {
    final thisWeek = mondayOf(today);
    for (var w = mondayOf(h.startDate.compareTo(today) > 0 ? today : h.startDate); w.compareTo(thisWeek) <= 0; w = addDays(w, 7)) {
      final p = weekProgress(h, logs, w);
      if (p.met && p.target > 0) {
        run++;
        if (run > best) best = run;
      } else if (p.target == 0 || w == thisWeek) {
        continue;
      } else {
        run = 0;
      }
    }
    return best;
  }
  for (var d = h.startDate.compareTo(today) > 0 ? today : h.startDate; d.compareTo(today) <= 0; d = addDays(d, 1)) {
    if (!h.isDue(d, weekdayBit(d))) continue;
    final s = logs[d]?.status;
    if (s == 'done') {
      run++;
      if (run > best) best = run;
    } else if (s == 'freeze' || s == 'pause' || d == today) {
      continue;
    } else {
      run = 0;
    }
  }
  return best;
}

/// Done and due days between two dates, and the rate (0-100).
({int done, int due, int? rate}) habitTotals(Habit h, Map<String, HabitLog> logs, String from, String to, String today) {
  var due = 0, done = 0;
  final start = from.compareTo(h.startDate) < 0 ? h.startDate : from;
  final end = to.compareTo(today) > 0 ? today : to;
  if (start.compareTo(end) > 0) return (done: 0, due: 0, rate: null);
  if (h.perWeek != null) {
    var open = 0;
    for (var d = start; d.compareTo(end) <= 0; d = addDays(d, 1)) {
      final s = logs[d]?.status;
      if (s == 'done') done++;
      if (s == 'pause' || (d == today && s != 'done')) continue;
      open++;
    }
    due = (open * h.perWeek! / 7).round();
  } else {
    for (var d = start; d.compareTo(end) <= 0; d = addDays(d, 1)) {
      final s = logs[d]?.status;
      if (s == 'done') done++;
      if (!h.isDue(d, weekdayBit(d)) || s == 'pause') continue;
      if (d == today && s != 'done') continue;
      due++;
    }
  }
  return (done: done, due: due, rate: due == 0 ? null : (done / due * 100).round().clamp(0, 100));
}
