import 'models.dart';

/// Everything the app reads and writes. [SupabaseApi] talks to the same
/// database as selfstacker.com; [DemoApi] keeps sample data in memory.
abstract class Api {
  static late Api instance;

  Future<Profile> profile();

  Future<DailyEntry> entry(String date);
  Future<void> saveEntry(String date, Map<String, dynamic> fields);
  Future<int> addWater(String date, int ml);

  Future<List<Habit>> habits();
  Future<List<HabitLog>> habitLogs(String from, String to);
  Future<void> setHabitLog(String habitId, String date, String? status, {num? value});
  Future<void> addHabit(Habit habit);
  Future<void> archiveHabit(String id);

  Future<List<Account>> accounts();
  Future<Account> addAccount(String name, String type);
  /// From [from] up to, but not including, [to].
  Future<List<Txn>> transactions(String from, String to);
  Future<void> addTransaction({required String type, required num amount, required String date, required String accountId, String? category, String? description});
  Future<void> deleteTransaction(String id);
  Future<List<Budget>> budgets();
  Future<void> setBudget(String? category, num limit);
  Future<void> deleteBudget(String id);

  Future<Goals> goals();
  Future<void> saveGoals(Map<String, dynamic> fields);
  Future<List<DailyEntry>> entries(String from, String to);

  Future<List<Task>> openTasks();
  Future<void> addTask({required String title, String? dueDate, String? dueTime, int priority = 2, String? repeat, String? focusDate});
  Future<void> deleteTask(String id);

  Future<TimeEntry?> runningTimer();
  Future<List<TimeEntry>> timeEntries(DateTime since);
  Future<TimeEntry> startTimer({required String label, bool deep = true, int? plannedMin});
  Future<void> stopTimer(String id);

  Future<List<Task>> topTasks(String date);
  /// Adds a task to a day's top 3 and returns its id.
  Future<String> addTopTask(String title, String date);
  /// Moves a task to another day: its place in a day's top 3, its due date, or both.
  Future<void> rescheduleTask(String id, {String? focusDate, String? dueDate});
  Future<void> setTaskDone(String id, bool done);
}

/// Generic table access for the simpler areas (goals, life, learn, travel…).
/// Every call is scoped to the signed-in user, as row-level security requires.
/// A null in [eq] matches SQL null.
abstract class Rows {
  static late Rows instance;

  /// The signed-in user's id (for shared household rows).
  String get uid;

  Future<List<Map<String, dynamic>>> list(String table, {Map<String, Object?> eq = const {}, String? order, bool ascending = true, int? limit, int offset = 0, String? gteColumn, String? gteValue});

  /// Rows where any of [columns] contains [q] (case-insensitive).
  Future<List<Map<String, dynamic>>> search(String table, List<String> columns, String q, {int limit = 6, String? order, bool ascending = false, Map<String, Object?> eq = const {}});

  /// Adds [rows] as yours, leaving any already there (same [onConflict] key)
  /// alone. Returns how many were added.
  Future<int> addMissing(String table, List<Map<String, dynamic>> rows, {String onConflict = 'id'});
  Future<Map<String, dynamic>> insert(String table, Map<String, dynamic> row);
  Future<void> update(String table, Map<String, Object?> match, Map<String, dynamic> values);
  Future<void> delete(String table, Map<String, Object?> match);
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]);
}
