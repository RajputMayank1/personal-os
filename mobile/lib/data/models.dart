// Rows from the existing Supabase tables (see supabase/migrations at the repo root).

num _n(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;
num? _nn(dynamic v) => v == null ? null : _n(v);

class Profile {
  Profile({required this.name, required this.currency, required this.timezone});
  final String name;
  final String currency;
  final String timezone;

  factory Profile.fromRow(Map<String, dynamic> r) =>
      Profile(name: (r['display_name'] as String?) ?? '', currency: (r['currency'] as String?)?.trim() ?? 'INR', timezone: (r['timezone'] as String?) ?? 'Asia/Kolkata');
}

/// daily_entries: one per user per date. Only the fields the core app edits.
class DailyEntry {
  DailyEntry(this.date, [Map<String, dynamic>? row]) : values = {...?row};
  final String date;
  final Map<String, dynamic> values;

  int? rating(String k) => (values[k] as num?)?.toInt();
  String? text(String k) => values[k] as String?;
  int? get waterMl => (values['water_ml'] as num?)?.toInt();
  int? get steps => (values['steps'] as num?)?.toInt();
  bool get hasCheckin => ['mood', 'energy', 'stress', 'went_well', 'note'].any((k) => values[k] != null);

  static const fields = [
    'mood', 'energy', 'stress', 'sleep_quality', 'bedtime', 'wake_time', 'water_ml', 'steps',
    'top_focus', 'went_well', 'could_improve', 'grateful_for', 'note', 'weight_kg',
  ];
}

class Habit {
  Habit({
    required this.id,
    required this.name,
    this.emoji,
    this.kind = 'build',
    this.days = 127,
    required this.startDate,
    this.color,
    this.timeOfDay = 'any',
    this.goalValue,
    this.goalUnit,
  });
  final String id;
  final String name;
  final String? emoji;
  final String kind;
  final int days;
  final String startDate;
  final String? color;
  final String timeOfDay;
  final num? goalValue;
  final String? goalUnit;

  bool isDue(String date, int bit) => date.compareTo(startDate) >= 0 && (days & (1 << bit)) != 0;

  factory Habit.fromRow(Map<String, dynamic> r) => Habit(
        id: r['id'] as String,
        name: r['name'] as String,
        emoji: r['emoji'] as String?,
        kind: (r['kind'] as String?) ?? 'build',
        days: (r['days'] as num?)?.toInt() ?? 127,
        startDate: r['start_date'] as String,
        color: r['color'] as String?,
        timeOfDay: (r['time_of_day'] as String?) ?? 'any',
        goalValue: _nn(r['goal_value']),
        goalUnit: r['goal_unit'] as String?,
      );

  Map<String, dynamic> toInsert() => {
        'name': name,
        'emoji': emoji,
        'kind': kind,
        'days': days,
        'start_date': startDate,
        'color': color,
        'time_of_day': timeOfDay,
        'goal_value': goalValue,
        'goal_unit': goalUnit,
      };
}

class HabitLog {
  HabitLog({required this.habitId, required this.date, required this.status, this.value});
  final String habitId;
  final String date;
  final String status; // done | freeze | pause | skip | partial
  final num? value;

  factory HabitLog.fromRow(Map<String, dynamic> r) =>
      HabitLog(habitId: r['habit_id'] as String, date: r['log_date'] as String, status: r['status'] as String, value: _nn(r['value']));
}

class Account {
  Account({required this.id, required this.name, required this.type, this.openingBalance = 0});
  final String id;
  final String name;
  final String type;
  final num openingBalance;

  factory Account.fromRow(Map<String, dynamic> r) =>
      Account(id: r['id'] as String, name: r['name'] as String, type: r['type'] as String, openingBalance: _n(r['opening_balance']));
}

class Txn {
  Txn({required this.id, required this.date, required this.amount, required this.type, this.category, required this.accountId, this.toAccountId, this.description});
  final String id;
  final String date;
  final num amount;
  final String type; // income | expense | transfer
  final String? category;
  final String accountId;
  final String? toAccountId;
  final String? description;

  factory Txn.fromRow(Map<String, dynamic> r) => Txn(
        id: r['id'] as String,
        date: r['occurred_on'] as String,
        amount: _n(r['amount']),
        type: r['type'] as String,
        category: r['category'] as String?,
        accountId: r['account_id'] as String,
        toAccountId: r['to_account_id'] as String?,
        description: r['description'] as String?,
      );
}

class Budget {
  Budget({required this.id, this.category, required this.limit});
  final String id;
  final String? category; // null = all spending
  final num limit;

  factory Budget.fromRow(Map<String, dynamic> r) => Budget(id: r['id'] as String, category: r['category'] as String?, limit: _n(r['monthly_limit']));
}

class Task {
  Task({required this.id, required this.title, required this.done});
  final String id;
  final String title;
  final bool done;

  factory Task.fromRow(Map<String, dynamic> r) => Task(id: r['id'] as String, title: r['title'] as String, done: r['status'] == 'completed');
}
