import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../core/server.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../habits/habit_calc.dart';

/// Streak freezes, as on the website (src/lib/calc/streaks.ts): a month's
/// allowance per habit and for the daily check-in, more with Pro, and streak
/// protection that spends one for a missed day by itself.
int habitFreezes() => Pro.pro ? 5 : 2;
int checkinFreezes() => Pro.pro ? 3 : 1;

/// The same fields as a check-in on the website (hasCheckin).
bool hasCheckin(Map<String, dynamic>? r) =>
    r != null && const ['mood', 'energy', 'stress', 'sleep_quality', 'bedtime', 'wake_time', 'top_focus', 'went_well', 'could_improve', 'grateful_for', 'note'].any((k) => r[k] != null && r[k] != '');

/// Consecutive logged days ending today (or yesterday if today isn't logged yet). Frozen days keep it going.
int loggingStreak(Set<String> logged, String today, [Set<String> frozen = const {}]) {
  var d = logged.contains(today) ? today : addDays(today, -1);
  var n = 0;
  for (var i = 0; i < 5000; i++) {
    if (logged.contains(d)) {
      n++;
    } else if (!frozen.contains(d)) {
      break;
    }
    d = addDays(d, -1);
  }
  return n;
}

int _usedIn(Set<String> frozen, String month) => frozen.where((d) => d.startsWith(month)).length;

class CheckinStreak {
  CheckinStreak(this.streak, this.left, this.freezable, this.saves);
  final int streak, left, saves;
  final String? freezable;
}

CheckinStreak checkinStreak(Set<String> logged, Set<String> frozen, String today, int perMonth) {
  final streak = loggingStreak(logged, today, frozen);
  final y = addDays(today, -1);
  String? freezable;
  var saves = 0;
  if (!logged.contains(y) && !frozen.contains(y) && _usedIn(frozen, y.substring(0, 7)) < perMonth) {
    final withFreeze = loggingStreak(logged, today, {...frozen, y});
    if (withFreeze > streak) {
      freezable = y;
      saves = withFreeze;
    }
  }
  final left = perMonth - _usedIn(frozen, today.substring(0, 7));
  return CheckinStreak(streak, left < 0 ? 0 : left, freezable, saves);
}

/// The most recent missed due day (within 3 days) a freeze would rescue, when it keeps a longer streak.
String? habitFreezable(Habit h, Map<String, HabitLog> logs, String today, int perMonth) {
  for (var i = 1; i <= 3; i++) {
    final d = addDays(today, -i);
    if (!h.isDue(d, weekdayBit(d))) continue;
    if (logs[d] != null) return null;
    final used = logs.values.where((l) => l.status == 'freeze' && l.date.substring(0, 7) == d.substring(0, 7)).length;
    if (used >= perMonth) return null;
    final before = currentStreak(h, logs, today);
    final after = currentStreak(h, {...logs, d: HabitLog(habitId: h.id, date: d, status: 'freeze')}, today);
    return after > before ? d : null;
  }
  return null;
}

/// What streak protection saved this time the app opened, shown on Today.
final streakSaved = ValueNotifier<Saved?>(null);

/// What streak protection saved, for a one-line note on Today.
class Saved {
  Saved(this.checkin, this.habits);
  final int? checkin;
  final List<String> habits;
  bool get any => checkin != null || habits.isNotEmpty;

  String get message {
    final parts = [
      if (checkin != null) 'your $checkin-day check-in streak',
      if (habits.length == 1) 'your “${habits.first}” streak' else if (habits.length > 1) '${habits.length} habit streaks',
    ];
    return 'Streak protection used a freeze for a missed day and kept ${parts.join(' and ')}.';
  }
}

/// Streak protection (Pro, on unless switched off): freezes a missed day that would end a streak.
Future<Saved> protectStreaks(List<Habit> habits, Map<String, Map<String, HabitLog>> logs) async {
  final none = Saved(null, []);
  if (!Pro.pro) return none;
  try {
    final settings = await Rows.instance.list('user_settings');
    if (settings.isNotEmpty && settings.first['auto_freeze'] == false) return none;
    final today = todayIso();
    final saved = <String>[];
    for (final h in habits) {
      final d = habitFreezable(h, logs[h.id] ?? const {}, today, habitFreezes());
      if (d == null) continue;
      try {
        await Api.instance.setHabitLog(h.id, d, 'freeze');
        (logs[h.id] ??= {})[d] = HabitLog(habitId: h.id, date: d, status: 'freeze');
        saved.add(h.name);
      } catch (_) {}
    }
    final since = addDays(today, -400);
    final r = await Future.wait([
      Rows.instance.list('daily_entries', gteColumn: 'entry_date', gteValue: since),
      Rows.instance.list('checkin_freezes', gteColumn: 'freeze_date', gteValue: since),
    ]);
    final logged = {for (final e in r[0]) if (hasCheckin(e)) '${e['entry_date']}'};
    final frozen = {for (final f in r[1]) '${f['freeze_date']}'};
    final s = checkinStreak(logged, frozen, today, checkinFreezes());
    int? checkin;
    if (s.freezable != null) {
      try {
        await Rows.instance.insert('checkin_freezes', {'freeze_date': s.freezable, 'auto': true});
        checkin = s.saves;
      } catch (_) {}
    }
    return Saved(checkin, saved);
  } catch (_) {
    return none;
  }
}

/// The daily check-in streak, from the last 400 days of check-ins and freezes.
Future<CheckinStreak> loadCheckinStreak() async {
  final t = todayIso();
  final since = addDays(t, -400);
  final r = await Future.wait([
    Rows.instance.list('daily_entries', gteColumn: 'entry_date', gteValue: since),
    Rows.instance.list('checkin_freezes', gteColumn: 'freeze_date', gteValue: since),
  ]);
  final logged = {for (final e in r[0]) if (hasCheckin(e)) '${e['entry_date']}'};
  final frozen = {for (final f in r[1]) '${f['freeze_date']}'};
  return checkinStreak(logged, frozen, t, checkinFreezes());
}
