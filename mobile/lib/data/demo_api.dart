import '../core/dates.dart';
import 'api.dart';
import 'models.dart';

/// Sample data kept in memory. Used with --dart-define=DEMO=true for
/// screenshots and UI work without a backend.
class DemoApi implements Api {
  DemoApi() {
    final t = todayIso();
    _habits.addAll([
      Habit(id: 'h1', name: 'Drink water', emoji: '💧', startDate: addDays(t, -60), color: 'sky', timeOfDay: 'morning', goalValue: 3, goalUnit: 'L'),
      Habit(id: 'h2', name: 'Morning walk', emoji: '🚶', startDate: addDays(t, -60), color: 'green', timeOfDay: 'morning'),
      Habit(id: 'h3', name: 'Read 10 pages', emoji: '📖', startDate: addDays(t, -60), color: 'violet', timeOfDay: 'evening'),
      Habit(id: 'h4', name: 'No sugar', emoji: '🍬', kind: 'quit', startDate: addDays(t, -60), color: 'rose'),
      Habit(id: 'h5', name: 'Meditate', emoji: '🧘', startDate: addDays(t, -60), color: 'amber', timeOfDay: 'morning'),
      Habit(id: 'h6', name: 'No-spend day', emoji: '💸', kind: 'quit', startDate: addDays(t, -60), color: 'violet'),
    ]);
    for (var i = 1; i < 40; i++) {
      final d = addDays(t, -i);
      if (i == 4) continue; // a rest day, so the cairn shelf shows one
      for (final h in _habits) {
        if ((i * h.id.codeUnitAt(1)) % 7 != 0) _logs['${h.id}|$d'] = HabitLog(habitId: h.id, date: d, status: 'done', at: _demoAt(d, h.id, i));
      }
    }
    _logs['h2|$t'] = HabitLog(habitId: 'h2', date: t, status: 'done', at: _demoAt(t, 'h2', 0));
    _accounts.addAll([Account(id: 'a1', name: 'HDFC Savings', type: 'bank', openingBalance: 42000), Account(id: 'a2', name: 'Cash', type: 'cash', openingBalance: 3000)]);
    var n = 0;
    void tx(int daysAgo, String type, num amount, String cat, String desc) =>
        _txns.add(Txn(id: 't${n++}', date: addDays(t, -daysAgo), amount: amount, type: type, category: cat, accountId: 'a1', description: desc));
    final day = parseIso(t).day;
    tx(day - 1, 'income', 85000, 'Salary', 'Salary');
    tx(0, 'expense', 180, 'Food', 'Lunch');
    tx(0, 'expense', 120, 'Travel', 'Metro');
    if (day > 2) tx(1, 'expense', 2400, 'Shopping', 'Shoes');
    if (day > 3) tx(2, 'expense', 649, 'Bills', 'Broadband');
    if (day > 4) tx(3, 'expense', 1250, 'Food', 'Groceries');
    if (day > 5) tx(4, 'expense', 450, 'Entertainment', 'Movie');
    // Everyday spending further back, so averages have eight weeks behind them.
    for (var i = day + 1; i < 60; i++) {
      if (i % 3 != 0) tx(i, 'expense', 140 + (i * 97) % 420, i.isEven ? 'Food' : 'Travel', i.isEven ? 'Lunch' : 'Cab');
      if (i % 9 == 0) tx(i, 'expense', 900 + (i * 53) % 900, 'Shopping', 'Online order');
    }
    _budgets.addAll([Budget(id: 'b1', limit: 30000), Budget(id: 'b2', category: 'Food', limit: 8000), Budget(id: 'b3', category: 'Shopping', limit: 4000)]);
    const wins = [
      'Shipped the settings screen and went for a long walk',
      'Cooked dinner instead of ordering in',
      'Finally called the bank about the card',
      'Read 40 pages before bed',
      'Morning run in the rain, felt great after',
      'Deep work block with no phone for two hours',
      'Long chat with Mom',
    ];
    const grateful = ['Chai on the balcony', 'A quiet Sunday', 'Friends who check in', 'Good sleep for once', 'Rahul helping with the move'];
    for (var i = 1; i < 45; i++) {
      final d = addDays(t, -i);
      final steps = 4000 + (i * 1733) % 7000;
      final active = steps >= 8000;
      _entries[d] = DailyEntry(d, {
        'mood': (active ? 4 : 3) + (i % 5 == 0 ? -1 : i % 4 == 0 ? 1 : 0),
        'energy': (active ? 4 : 3) - (i % 6 == 0 ? 1 : 0),
        'stress': (active ? 2 : 3) + (i % 5 == 0 ? 1 : 0),
        'water_ml': 1500 + (i * 370) % 1500,
        'steps': steps,
        'bedtime': ['23:10', '23:45', '00:20', '22:50'][i % 4],
        'wake_time': ['06:40', '07:10', '07:30', '06:20'][i % 4],
        'sleep_quality': 2 + (i * 3) % 4,
        'weight_kg': 74.8 - i * 0.04 + (i % 3) * 0.2,
        if (i % 2 == 0) 'went_well': wins[(i ~/ 2) % wins.length],
        if (i % 3 == 0) 'grateful_for': grateful[(i ~/ 3) % grateful.length],
      });
    }
    _entries[t] = DailyEntry(t, {'water_ml': 1250, 'steps': 4200, 'mood': 4, 'energy': 3, 'weight_kg': 73.1, 'bedtime': '23:35', 'wake_time': '06:50'});
    _tasks.addAll([
      Task(id: 'k1', title: 'Finish the quarterly report', done: true, focusDate: t, priority: 1),
      Task(id: 'k2', title: 'Call the bank about the card', done: false, focusDate: t),
      Task(id: 'k3', title: 'Pay electricity bill', done: false, dueDate: addDays(t, -1), priority: 1),
      Task(id: 'k4', title: 'Gym', done: false, dueDate: t, dueTime: '18:30', repeat: 'weekdays'),
      Task(id: 'k5', title: 'Book train tickets for the weekend', done: false, dueDate: addDays(t, 2)),
      Task(id: 'k6', title: 'Renew car insurance', done: false, dueDate: addDays(t, 12), priority: 1),
      Task(id: 'k7', title: 'Look into a standing desk', done: false, priority: 4),
    ]);
    final now = DateTime.now();
    for (var i = 0; i < 7; i++) {
      final day = DateTime(now.year, now.month, now.day - i, 10);
      _time.add(TimeEntry(id: 'f$i', label: i.isEven ? 'Deep work' : 'Study', startedAt: day, endedAt: day.add(Duration(minutes: 50 + i * 15)), deep: true, plannedMin: 50));
    }
    for (var i = 7; i < 56; i++) {
      if (i % 7 == 2 || i % 5 == 0) continue; // days off
      final day = DateTime(now.year, now.month, now.day - i, 10);
      _time.add(TimeEntry(id: 'f$i', label: i.isEven ? 'Deep work' : 'Study', startedAt: day, endedAt: day.add(Duration(minutes: 35 + (i * 17) % 70)), deep: true, plannedMin: 50));
    }
  }

  final _habits = <Habit>[];
  final _logs = <String, HabitLog>{};
  final _accounts = <Account>[];
  final _txns = <Txn>[];
  final _budgets = <Budget>[];
  final _entries = <String, DailyEntry>{};
  final _tasks = <Task>[];
  final _time = <TimeEntry>[];
  var _goals = const Goals(weightKg: 70);
  var _id = 1000;
  String _next() => 'demo${_id++}';
  Future<T> _ok<T>(T v) => Future.delayed(const Duration(milliseconds: 120), () => v);

  @override
  Future<Profile> profile() => _ok(Profile(name: 'Mayank', currency: 'INR', timezone: 'Asia/Kolkata'));

  @override
  Future<DailyEntry> entry(String date) => _ok(DailyEntry(date, _entries[date]?.values));

  @override
  Future<void> saveEntry(String date, Map<String, dynamic> fields) async {
    _entries[date] = DailyEntry(date, {...?_entries[date]?.values, ...fields});
  }

  @override
  Future<int> addWater(String date, int ml) async {
    final e = await entry(date);
    final total = ((e.waterMl ?? 0) + ml).clamp(0, 20000);
    await saveEntry(date, {'water_ml': total});
    return total;
  }

  @override
  Future<List<Habit>> habits() => _ok(List.of(_habits));

  @override
  Future<List<HabitLog>> habitLogs(String from, String to) =>
      _ok(_logs.values.where((l) => l.date.compareTo(from) >= 0 && l.date.compareTo(to) <= 0).toList());

  @override
  Future<void> setHabitLog(String habitId, String date, String? status, {num? value}) async {
    if (status == null) {
      _logs.remove('$habitId|$date');
    } else {
      final before = _logs['$habitId|$date'];
      _logs['$habitId|$date'] = HabitLog(habitId: habitId, date: date, status: status, value: value, at: before?.status == status ? before?.at : DateTime.now());
    }
  }

  @override
  Future<void> addHabit(Habit habit) => _ok(_habits.add(Habit(
        id: _next(),
        name: habit.name,
        emoji: habit.emoji,
        kind: habit.kind,
        days: habit.days,
        startDate: habit.startDate,
        color: habit.color,
        timeOfDay: habit.timeOfDay,
        goalValue: habit.goalValue,
        goalUnit: habit.goalUnit,
      )));

  @override
  Future<void> archiveHabit(String id) => _ok(_habits.removeWhere((h) => h.id == id));

  @override
  Future<List<Account>> accounts() => _ok(List.of(_accounts));

  @override
  Future<Account> addAccount(String name, String type) async {
    final a = Account(id: _next(), name: name, type: type);
    _accounts.add(a);
    return a;
  }

  @override
  Future<List<Txn>> transactions(String from, String to) =>
      _ok(_txns.where((x) => x.date.compareTo(from) >= 0 && x.date.compareTo(to) < 0).toList()..sort((a, b) => b.date.compareTo(a.date)));

  @override
  Future<void> addTransaction({required String type, required num amount, required String date, required String accountId, String? category, String? description}) =>
      _ok(_txns.insert(0, Txn(id: _next(), date: date, amount: amount, type: type, category: category, accountId: accountId, description: description)));

  @override
  Future<void> deleteTransaction(String id) => _ok(_txns.removeWhere((t) => t.id == id));

  @override
  Future<List<Budget>> budgets() => _ok(List.of(_budgets));

  @override
  Future<void> setBudget(String? category, num limit) async {
    _budgets.removeWhere((b) => b.category == category);
    _budgets.add(Budget(id: _next(), category: category, limit: limit));
  }

  @override
  Future<void> deleteBudget(String id) => _ok(_budgets.removeWhere((b) => b.id == id));

  @override
  Future<List<Task>> topTasks(String date) => _ok(_tasks.where((t) => t.focusDate == date).toList());

  @override
  Future<String> addTopTask(String title, String date) async {
    await addTask(title: title, focusDate: date);
    return _tasks.last.id;
  }

  @override
  Future<void> rescheduleTask(String id, {String? focusDate, String? dueDate}) async {
    final i = _tasks.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final o = _tasks[i];
    _tasks[i] = Task(id: id, title: o.title, done: o.done, dueDate: dueDate ?? o.dueDate, dueTime: o.dueTime, focusDate: focusDate ?? o.focusDate, priority: o.priority, repeat: o.repeat, tags: o.tags);
  }

  @override
  Future<void> setTaskDone(String id, bool done) async {
    final i = _tasks.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final o = _tasks[i];
    _tasks[i] = Task(id: id, title: o.title, done: done, dueDate: o.dueDate, dueTime: o.dueTime, focusDate: o.focusDate, priority: o.priority, repeat: o.repeat);
  }

  @override
  Future<Goals> goals() => _ok(_goals);

  @override
  Future<void> saveGoals(Map<String, dynamic> f) async => _goals = Goals(
        waterMl: f['water_goal_ml'] ?? _goals.waterMl,
        steps: f['steps_goal'] ?? _goals.steps,
        sleepMin: f['sleep_goal_min'] ?? _goals.sleepMin,
        weightKg: f.containsKey('weight_goal_kg') ? f['weight_goal_kg'] : _goals.weightKg,
        deepWorkMin: f['deep_work_goal_min'] ?? _goals.deepWorkMin,
      );

  @override
  Future<List<DailyEntry>> entries(String from, String to) =>
      _ok(_entries.values.where((e) => e.date.compareTo(from) >= 0 && e.date.compareTo(to) <= 0).toList()..sort((a, b) => b.date.compareTo(a.date)));

  @override
  Future<List<Task>> openTasks() => _ok(_tasks.where((t) => !t.done).toList());

  @override
  Future<void> addTask({required String title, String? dueDate, String? dueTime, int priority = 2, String? repeat, String? focusDate}) =>
      _ok(_tasks.add(Task(id: _next(), title: title, done: false, dueDate: dueDate, dueTime: dueTime, priority: priority, repeat: repeat, focusDate: focusDate)));

  @override
  Future<void> deleteTask(String id) => _ok(_tasks.removeWhere((t) => t.id == id));

  @override
  Future<TimeEntry?> runningTimer() => _ok(_time.where((e) => e.endedAt == null).firstOrNull);

  @override
  Future<List<TimeEntry>> timeEntries(DateTime since) => _ok(_time.where((e) => !e.startedAt.isBefore(since)).toList());

  @override
  Future<TimeEntry> startTimer({required String label, bool deep = true, int? plannedMin}) async {
    final e = TimeEntry(id: _next(), label: label, startedAt: AppClock.now(), deep: deep, plannedMin: plannedMin);
    _time.insert(0, e);
    return e;
  }

  @override
  Future<void> stopTimer(String id) async {
    final i = _time.indexWhere((e) => e.id == id);
    if (i < 0) return;
    final o = _time[i];
    _time[i] = TimeEntry(id: o.id, label: o.label, startedAt: o.startedAt, endedAt: AppClock.now(), deep: o.deep, plannedMin: o.plannedMin);
  }
}

/// A believable tick time for demo logs: water and the walk in the morning,
/// reading at night, the no-sugar check anywhere in the day.
DateTime _demoAt(String date, String habitId, int salt) {
  final d = parseIso(date);
  final (h, m) = switch (habitId) {
    'h1' => (7 + salt % 3, 10),
    'h2' => (8, 5 + salt % 50),
    'h3' => (21, 30),
    'h5' => (6, 40 + salt % 15),
    'h6' => (22, 0),
    _ => (12 + salt % 9, 0),
  };
  return DateTime(d.year, d.month, d.day, h, m);
}
