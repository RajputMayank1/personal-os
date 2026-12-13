import '../../core/dates.dart';
import '../../data/api.dart';
import 'parse.dart';

/// Saves each understood piece where it belongs, for today. Mirrors
/// saveQuickLog in src/features/quicklog/actions.ts.
Future<String> saveQuickLog(List<LogItem> items) async {
  final api = Api.instance;
  final today = todayIso();
  final saved = <String>[];
  final failed = <String>[];

  Future<void> attempt(String what, int count, Future<void> Function() f) async {
    try {
      await f();
      saved.addAll(List.filled(count, what));
    } catch (_) {
      failed.add(what);
    }
  }

  // Money goes to the first account, or a new Cash account.
  final money = items.where((i) => i.kind == 'expense' || i.kind == 'income').toList();
  if (money.isNotEmpty) {
    await attempt('money', money.length, () async {
      final accounts = await api.accounts();
      final account = accounts.isNotEmpty ? accounts.first.id : (await api.addAccount('Cash', 'cash')).id;
      for (final m in money) {
        await api.addTransaction(type: m.kind, amount: m.amount!, date: today, accountId: account, category: m.category, description: m.text);
      }
    });
  }

  // Water adds up.
  for (final w in items.where((i) => i.kind == 'water')) {
    await attempt('water', 1, () async {
      var left = w.value!.toInt();
      while (left > 0) {
        final step = left > 5000 ? 5000 : left;
        await api.addWater(today, step);
        left -= step;
      }
    });
  }

  // One record a day: steps, weight, sleep, feelings and journal text.
  final day = <String, dynamic>{};
  final journal = {'went_well': <String>[], 'grateful_for': <String>[], 'note': <String>[]};
  var dayCount = 0;
  for (final i in items) {
    switch (i.kind) {
      case 'steps':
        day['steps'] = i.value;
      case 'weight':
        day['weight_kg'] = i.value;
      case 'sleep':
        if (i.bedtime != null) day['bedtime'] = i.bedtime;
        if (i.wakeTime != null) day['wake_time'] = i.wakeTime;
      case 'mood' || 'energy' || 'stress':
        day[i.kind] = i.value;
      case 'win' || 'workout':
        journal['went_well']!.add(i.text!);
      case 'grateful':
        journal['grateful_for']!.add(i.text!);
      case 'note':
        journal['note']!.add(i.text!);
      default:
        continue;
    }
    dayCount++;
  }
  if (dayCount > 0) {
    await attempt('check-in', dayCount, () async {
      if (journal.values.any((v) => v.isNotEmpty)) {
        final existing = await api.entry(today);
        journal.forEach((field, lines) {
          if (lines.isEmpty) return;
          final before = existing.text(field) ?? '';
          final add = lines.where((l) => !before.contains(l));
          if (add.isEmpty) return;
          final joined = [before, ...add].where((s) => s.isNotEmpty).join('\n');
          final max = field == 'note' ? 10000 : 4000;
          day[field] = joined.length > max ? joined.substring(0, max) : joined;
        });
      }
      if (day.isNotEmpty) await api.saveEntry(today, day);
    });
  }

  // Habits.
  final habits = items.where((i) => i.kind == 'habit').toList();
  if (habits.isNotEmpty) {
    await attempt('habit', habits.length, () async {
      for (final h in habits) {
        await api.setHabitLog(h.habitId!, today, 'done');
      }
    });
  }

  // Tasks for tomorrow: tomorrow's top 3, then due tomorrow.
  final later = items.where((i) => i.kind == 'task' && i.tomorrow).toList();
  if (later.isNotEmpty) {
    final tomorrow = addDays(today, 1);
    await attempt('task', later.length, () async {
      final room = (3 - (await api.topTasks(tomorrow)).length).clamp(0, 3);
      for (final (n, t) in later.indexed) {
        if (n < room) {
          await api.addTopTask(t.text!, tomorrow);
        } else {
          await api.addTask(title: t.text!, dueDate: tomorrow);
        }
      }
    });
  }

  // Tasks: today's top 3.
  final tasks = items.where((i) => i.kind == 'task' && !i.tomorrow).toList();
  if (tasks.isNotEmpty) {
    final existing = await api.topTasks(today);
    final room = (3 - existing.length).clamp(0, 3);
    final fit = tasks.take(room).toList();
    if (fit.isNotEmpty) {
      await attempt('task', fit.length, () async {
        for (final t in fit) {
          await api.addTopTask(t.text!, today);
        }
      });
    }
    final over = tasks.length - fit.length;
    if (over > 0) failed.add('$over task${over == 1 ? '' : 's'} (today already has 3)');
  }

  if (saved.isEmpty) throw Exception("Couldn't save ${failed.isEmpty ? 'that' : failed.join(', ')}. Please try again.");
  final msg = 'Saved ${saved.length} ${saved.length == 1 ? 'thing' : 'things'}';
  return failed.isEmpty ? msg : '$msg. Not saved: ${failed.join(', ')}.';
}
