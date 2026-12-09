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
    ]);
    for (var i = 1; i < 40; i++) {
      final d = addDays(t, -i);
      for (final h in _habits) {
        if ((i * h.id.codeUnitAt(1)) % 7 != 0) _logs['${h.id}|$d'] = HabitLog(habitId: h.id, date: d, status: 'done');
      }
    }
    _logs['h2|$t'] = HabitLog(habitId: 'h2', date: t, status: 'done');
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
    _budgets.addAll([Budget(id: 'b1', limit: 30000), Budget(id: 'b2', category: 'Food', limit: 8000), Budget(id: 'b3', category: 'Shopping', limit: 4000)]);
    _entries[t] = DailyEntry(t, {'water_ml': 1250, 'steps': 4200, 'mood': 4, 'energy': 3});
    _tasks.addAll([Task(id: 'k1', title: 'Finish the quarterly report', done: true), Task(id: 'k2', title: 'Call the bank about the card', done: false)]);
  }

  final _habits = <Habit>[];
  final _logs = <String, HabitLog>{};
  final _accounts = <Account>[];
  final _txns = <Txn>[];
  final _budgets = <Budget>[];
  final _entries = <String, DailyEntry>{};
  final _tasks = <Task>[];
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
      _logs['$habitId|$date'] = HabitLog(habitId: habitId, date: date, status: status, value: value);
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
  Future<List<Task>> topTasks(String date) => _ok(date == todayIso() ? List.of(_tasks) : <Task>[]);

  @override
  Future<void> addTopTask(String title, String date) => _ok(_tasks.add(Task(id: _next(), title: title, done: false)));

  @override
  Future<void> setTaskDone(String id, bool done) async {
    final i = _tasks.indexWhere((t) => t.id == id);
    if (i >= 0) _tasks[i] = Task(id: id, title: _tasks[i].title, done: done);
  }
}
