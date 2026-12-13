import '../core/dates.dart';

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

  factory DailyEntry.fromRow(Map<String, dynamic> r) => DailyEntry(r['entry_date'] as String, r);
  final String date;
  final Map<String, dynamic> values;

  int? rating(String k) => (values[k] as num?)?.toInt();
  String? text(String k) => values[k] as String?;
  int? get waterMl => (values['water_ml'] as num?)?.toInt();
  int? get steps => (values['steps'] as num?)?.toInt();
  num? get weightKg => values['weight_kg'] as num?;

  /// Minutes slept, from bedtime the night before to waking up.
  int? get sleepMin {
    final b = text('bedtime'), w = text('wake_time');
    if (b == null || w == null) return null;
    int m(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));
    return ((m(w) - m(b)) % 1440 + 1440) % 1440;
  }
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
    this.perWeek,
    this.moneyPerDay,
    this.autoFrom,
    this.goalId,
    this.challengeId,
    Map<String, dynamic>? props,
  }) : props = props ?? {};
  final String id;
  final String name;

  /// Your own column values (habit sheet), keyed by column id.
  final Map<String, dynamic> props;
  /// "3 times a week": any day counts, and the streak is in weeks.
  final int? perWeek;
  /// Money saved (quit) or saved by doing it (build) each day it's kept.
  final num? moneyPerDay;
  /// Ticked off by another area: workout, focus, reading, steps or water (a database trigger does it).
  final String? autoFrom;
  final String? goalId;
  final String? challengeId;
  final String? emoji;
  final String kind;
  final int days;
  final String startDate;
  final String? color;
  final String timeOfDay;
  final num? goalValue;
  final String? goalUnit;

  bool isDue(String date, int bit) => date.compareTo(startDate) >= 0 && (perWeek != null || (days & (1 << bit)) != 0);

  static const columns = 'id,name,emoji,kind,days,start_date,color,time_of_day,goal_value,goal_unit,per_week,money_per_day,auto_from,goal_id,challenge_id,props';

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
        perWeek: (r['per_week'] as num?)?.toInt(),
        moneyPerDay: _nn(r['money_per_day']),
        autoFrom: r['auto_from'] as String?,
        goalId: r['goal_id'] as String?,
        challengeId: r['challenge_id'] as String?,
        props: r['props'] is Map ? Map<String, dynamic>.from(r['props'] as Map) : null,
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
        'per_week': perWeek,
        'money_per_day': moneyPerDay,
        'auto_from': kind == 'quit' ? null : autoFrom,
        'goal_id': kind == 'quit' ? null : goalId,
      };
}

class HabitLog {
  HabitLog({required this.habitId, required this.date, required this.status, this.value, this.at});
  final String habitId;
  final String date;
  final String status; // done | freeze | pause | skip | partial
  final num? value;

  /// When it was ticked (the row's created_at), so the Daily Cairn stacks a
  /// day's stones in the order you lived it. Null on rows read without it.
  final DateTime? at;

  factory HabitLog.fromRow(Map<String, dynamic> r) => HabitLog(
        habitId: r['habit_id'] as String,
        date: r['log_date'] as String,
        status: r['status'] as String,
        value: _nn(r['value']),
        at: r['created_at'] == null ? null : DateTime.tryParse('${r['created_at']}'),
      );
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
  Task({required this.id, required this.title, required this.done, this.dueDate, this.dueTime, this.focusDate, this.priority = 2, this.repeat, this.tags = const []});
  final String id;
  final String title;
  final bool done;
  final String? dueDate;
  final String? dueTime; // HH:MM
  final String? focusDate;
  final int priority; // 1 high … 4 low, 2 normal
  final String? repeat; // daily | weekdays | weekly | monthly
  final List<String> tags;

  static const columns = 'id,title,status,due_date,due_time,focus_date,priority,repeat,tags';

  factory Task.fromRow(Map<String, dynamic> r) => Task(
        id: r['id'] as String,
        title: r['title'] as String,
        done: r['status'] == 'completed',
        dueDate: r['due_date'] as String?,
        dueTime: (r['due_time'] as String?)?.substring(0, 5),
        focusDate: r['focus_date'] as String?,
        priority: (r['priority'] as num?)?.toInt() ?? 2,
        repeat: r['repeat'] as String?,
        tags: [for (final t in (r['tags'] as List?) ?? const []) '$t'],
      );
}

/// Daily goals from user_settings.
class Goals {
  const Goals({this.waterMl = 2500, this.steps = 8000, this.sleepMin = 480, this.weightKg, this.deepWorkMin = 120});
  final int waterMl, steps, sleepMin, deepWorkMin;
  final num? weightKg;

  factory Goals.fromRow(Map<String, dynamic> r) => Goals(
        waterMl: (r['water_goal_ml'] as num?)?.toInt() ?? 2500,
        steps: (r['steps_goal'] as num?)?.toInt() ?? 8000,
        sleepMin: (r['sleep_goal_min'] as num?)?.toInt() ?? 480,
        weightKg: _nn(r['weight_goal_kg']),
        deepWorkMin: (r['deep_work_goal_min'] as num?)?.toInt() ?? 120,
      );
}

/// time_entries: a focus session or timer. Open while endedAt is null.
class TimeEntry {
  TimeEntry({required this.id, required this.label, required this.startedAt, this.endedAt, this.deep = false, this.plannedMin});
  final String id;
  final String label;
  final DateTime startedAt;
  final DateTime? endedAt;
  final bool deep;
  final int? plannedMin;

  int get minutes => ((endedAt ?? AppClock.now()).difference(startedAt).inSeconds / 60).round();

  static const columns = 'id,label,started_at,ended_at,deep,planned_min';

  factory TimeEntry.fromRow(Map<String, dynamic> r) => TimeEntry(
        id: r['id'] as String,
        label: r['label'] as String,
        startedAt: AppClock.wall(DateTime.parse(r['started_at'] as String)),
        endedAt: r['ended_at'] == null ? null : AppClock.wall(DateTime.parse(r['ended_at'] as String)),
        deep: r['deep'] == true,
        plannedMin: (r['planned_min'] as num?)?.toInt(),
      );
}
