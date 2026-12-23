import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import 'habit_calc.dart';

/// Habits and their recent logs, shared by Today and the Habits page.
class HabitsStore extends ChangeNotifier {
  List<Habit> habits = [];
  Map<String, Map<String, HabitLog>> logs = {};
  bool loading = true;

  /// Couldn't load, and there's nothing from an earlier load to show.
  bool get failed => !loading && error != null && habits.isEmpty;
  Object? error;
  String today = todayIso();

  static const historyDays = 120;

  Future<void> load() async {
    today = todayIso();
    try {
      final api = Api.instance;
      final r = await Future.wait([api.habits(), api.habitLogs(addDays(today, -historyDays), addDays(today, 1))]);
      habits = r[0] as List<Habit>;
      logs = indexLogs(r[1] as List<HabitLog>);
      error = null;
    } catch (e) {
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  HabitLog? logFor(String habitId, String date) => logs[habitId]?[date];

  List<Habit> dueOn(String date) => habits.where((h) => h.isDue(date, weekdayBit(date))).toList();

  int streak(Habit h) => currentStreak(h, logs[h.id] ?? {}, today);

  /// Sets a day's status optimistically, rolling back if the save fails.
  Future<void> setStatus(Habit h, String date, String? status, {num? value}) async {
    final before = logFor(h.id, date);
    final day = logs[h.id] ??= {};
    if (status == null) {
      day.remove(date);
    } else {
      day[date] = HabitLog(habitId: h.id, date: date, status: status, value: value, at: before?.status == status ? before?.at : DateTime.now());
    }
    notifyListeners();
    try {
      await Api.instance.setHabitLog(h.id, date, status, value: value);
    } catch (e) {
      if (before == null) {
        day.remove(date);
      } else {
        day[date] = before;
      }
      notifyListeners();
      rethrow;
    }
  }

  /// Logs an amount toward a daily goal: reaching it marks the day done.
  Future<void> logAmount(Habit h, String date, num value) {
    if (value <= 0) return setStatus(h, date, null);
    final goal = h.goalValue ?? 0;
    return setStatus(h, date, goal > 0 && value < goal ? 'partial' : 'done', value: value);
  }

  Future<void> add(Habit h) async {
    await Api.instance.addHabit(h);
    await load();
  }

  Future<void> update(Habit h) async {
    await Rows.instance.update('habits', {'id': h.id}, h.toInsert()..remove('start_date'));
    await load();
  }

  Future<void> restore(String id) async {
    await Rows.instance.update('habits', {'id': id}, {'archived': false});
    await load();
  }

  Future<void> archive(Habit h) async {
    await Api.instance.archiveHabit(h.id);
    await load();
  }
}
