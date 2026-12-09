import '../../core/dates.dart';
import '../../data/models.dart';

/// Days that keep a streak going. A skip or a missed day breaks it.
const keepsStreak = {'done', 'freeze', 'pause'};

/// Current streak in due days, counting back from today (today only counts
/// once it's done, so an open day doesn't break the streak).
int currentStreak(Habit h, Map<String, HabitLog> logs, String today) {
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

String describeDays(int days) {
  if (days == 127) return 'Every day';
  if (days == 62) return 'Weekdays';
  if (days == 65) return 'Weekends';
  return [1, 2, 3, 4, 5, 6, 0].where((d) => days & (1 << d) != 0).map((d) => weekdayShort[d]).join(', ');
}

const timeOfDayLabels = {'morning': 'Morning', 'afternoon': 'Afternoon', 'evening': 'Evening', 'any': 'Anytime'};
const timeOfDayOrder = ['morning', 'afternoon', 'evening', 'any'];
