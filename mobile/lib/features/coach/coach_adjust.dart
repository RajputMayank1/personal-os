import '../../core/dates.dart';
import '../../data/models.dart';

/// The coach that acts: after a rough week it offers to lighten a day for
/// you, by moving tasks to later days, resting some habits (a pause, which
/// never breaks a streak) and adding one small thing that helps you recover.
/// Worked out here from your numbers; with Pro and AI the coach can pick the
/// changes itself (see the "coach-adjust" server action), using the same shape.

/// How the last 7 days went, against your goals and the 7 days before.
class WeekStrain {
  WeekStrain({required this.rough, required this.reasons, required this.facts, required this.lead});
  final bool rough;

  /// Plain sentences, e.g. "Your mood averaged 2.3 out of 5".
  final List<String> reasons;

  /// Numbers for the AI: mood_avg, stress_avg, energy_avg, sleep_avg_min,
  /// sleep_goal_min, habit_rate, habit_rate_before, checkins.
  final Map<String, num> facts;

  /// The area that's hurting most: sleep, stress, mood, energy or habits.
  final String? lead;
}

double? _avg(Iterable<int?> xs) {
  final v = xs.whereType<int>().toList();
  return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
}

double? _rate(List<Habit> habits, Map<String, String> logs, String from, String to) {
  var due = 0, hit = 0;
  for (var d = from; d.compareTo(to) <= 0; d = addDays(d, 1)) {
    for (final h in habits) {
      if (h.perWeek != null || !h.isDue(d, weekdayBit(d))) continue;
      final s = logs['${h.id}|$d'];
      if (s == 'pause' || s == 'skip') continue;
      due++;
      if (s == 'done' || s == 'freeze') hit++;
    }
  }
  return due < 5 ? null : hit / due;
}

String _one(num v) => v.toStringAsFixed(1).replaceAll('.0', '');

/// Looks at the 7 days up to [today] (and the 7 before, for habits). A week
/// is rough when two things are off, or mood alone is very low. Needs three
/// check-ins, so a quiet week of not logging never counts as a bad one.
WeekStrain weekStrain({
  required String today,
  required Map<String, DailyEntry> entries,
  required Goals goals,
  required List<Habit> habits,
  required Map<String, String> logs, // habitId|date -> status
}) {
  final from = addDays(today, -6);
  final week = [for (var d = from; d.compareTo(today) <= 0; d = addDays(d, 1)) entries[d]].whereType<DailyEntry>().toList();
  final checkins = week.where((e) => e.rating('mood') != null || e.rating('stress') != null || e.rating('energy') != null).length;
  final mood = _avg(week.map((e) => e.rating('mood')));
  final stress = _avg(week.map((e) => e.rating('stress')));
  final energy = _avg(week.map((e) => e.rating('energy')));
  final sleepNights = week.map((e) => e.sleepMin).whereType<int>().toList();
  final sleep = sleepNights.length < 3 ? null : sleepNights.reduce((a, b) => a + b) / sleepNights.length;
  // Habits up to yesterday: today isn't over yet.
  final rate = _rate(habits, logs, from, addDays(today, -1));
  final before = _rate(habits, logs, addDays(today, -13), addDays(today, -7));

  final facts = <String, num>{
    'checkins': checkins,
    if (mood != null) 'mood_avg': double.parse(mood.toStringAsFixed(1)),
    if (stress != null) 'stress_avg': double.parse(stress.toStringAsFixed(1)),
    if (energy != null) 'energy_avg': double.parse(energy.toStringAsFixed(1)),
    if (sleep != null) 'sleep_avg_min': sleep.round(),
    'sleep_goal_min': goals.sleepMin,
    if (rate != null) 'habit_rate': (rate * 100).round(),
    if (before != null) 'habit_rate_before': (before * 100).round(),
  };

  // Each sign of strain with how far off it is, so the worst one leads.
  final signs = <(String, double, String)>[];
  if (checkins >= 3) {
    if (mood != null && mood <= 2.5) signs.add(('mood', 3 - mood, 'Your mood averaged ${_one(mood)} out of 5'));
    if (stress != null && stress >= 3.5) signs.add(('stress', stress - 3, 'Your stress averaged ${_one(stress)} out of 5'));
    if (energy != null && energy <= 2.5) signs.add(('energy', 3 - energy, 'Your energy averaged ${_one(energy)} out of 5'));
  }
  if (sleep != null && goals.sleepMin > 0 && sleep < goals.sleepMin - 45) {
    final short = (goals.sleepMin - sleep).round();
    signs.add(('sleep', short / 60, 'You slept ${short >= 60 ? '${_one(short / 60)} h' : '$short min'} a night less than your goal'));
  }
  if (rate != null && before != null && before - rate >= 0.2 && rate < 0.6) {
    signs.add(('habits', (before - rate) * 2, 'Habits fell from ${(before * 100).round()}% to ${(rate * 100).round()}%'));
  }
  signs.sort((a, b) => b.$2.compareTo(a.$2));
  final veryLow = checkins >= 3 && mood != null && mood <= 2;
  final rough = signs.length >= 2 || veryLow;
  return WeekStrain(rough: rough, reasons: [for (final s in signs) s.$3], facts: facts, lead: signs.isEmpty ? null : signs.first.$1);
}

/// One change the coach makes. Kept as JSON on the phone so it can be undone.
class PlanChange {
  PlanChange.move({required this.id, required this.title, required String from, required String to, required this.field, this.why = ''})
      : kind = 'move',
        date = from,
        toDate = to;
  PlanChange.rest({required this.id, required this.title, required this.date, this.why = ''})
      : kind = 'rest',
        toDate = null,
        field = null;
  PlanChange.add({required this.title, required this.date, this.why = ''})
      : kind = 'add',
        id = null,
        toDate = null,
        field = null;

  final String kind; // move | rest | add
  final String? id; // task or habit id; for add, filled in once saved
  final String title;
  final String date; // the day being lightened
  final String? toDate; // move: the new day
  final String? field; // move: focus_date or due_date
  final String why;

  String? savedId; // add: the new task's id, for undo

  String get label => switch (kind) {
        'move' => 'Move “$title” to ${dayName(toDate!, date)}',
        'rest' => 'Rest “$title” (a pause keeps your streak)',
        _ => 'Add “$title”',
      };

  /// The same, once made.
  String get doneLabel => switch (kind) {
        'move' => 'Moved “$title” to ${dayName(toDate!, date)}',
        'rest' => 'Resting “$title”',
        _ => 'Added “$title”',
      };

  Map<String, dynamic> toJson() => {'kind': kind, 'id': id, 'title': title, 'date': date, 'to': toDate, 'field': field, 'why': why, 'saved': savedId};

  static PlanChange? fromJson(Map<String, dynamic> j) {
    final kind = j['kind'], title = '${j['title'] ?? ''}', date = '${j['date'] ?? ''}', why = '${j['why'] ?? ''}';
    final c = switch (kind) {
      'move' => PlanChange.move(id: '${j['id']}', title: title, from: date, to: '${j['to']}', field: '${j['field']}', why: why),
      'rest' => PlanChange.rest(id: '${j['id']}', title: title, date: date, why: why),
      'add' => PlanChange.add(title: title, date: date, why: why),
      _ => null,
    };
    if (c != null && j['saved'] is String) c.savedId = j['saved'] as String;
    return c;
  }
}

/// "tomorrow", "Wednesday" or "Mon 21 Dec", seen from [from].
String dayName(String date, String from) {
  final gap = parseIso(date).difference(parseIso(from)).inDays;
  if (gap == 1) return from == todayIso() ? 'tomorrow' : 'the next day';
  if (gap > 1 && gap < 7) return const ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'][weekdayBit(date)];
  return shortDate(date);
}

/// The coach's offer for one day: a headline, a kind word, and the changes.
class DayAdjust {
  DayAdjust({required this.day, required this.headline, required this.message, required this.changes, this.byAi = false});
  final String day;
  final String headline, message;
  final List<PlanChange> changes;
  final bool byAi;
}

/// The day the coach lightens: today in the morning, tomorrow from noon on.
String adjustDay(DateTime now, String today) => now.hour < 12 ? today : addDays(today, 1);

/// Open tasks on [day]: in its top 3, or due that day.
List<Task> tasksOn(List<Task> open, String day) => [for (final t in open) if (!t.done && (t.focusDate == day || t.dueDate == day)) t];

/// The small recovery step for the area that's hurting most.
String recoveryStep(String? lead) => switch (lead) {
      'sleep' => 'Early night: phone away by 10 pm',
      'energy' => 'Proper lunch break, away from screens',
      'habits' => 'Do the 2-minute version of one habit',
      _ => '20-minute walk outside, no phone',
    };

/// The rules version of the coach's offer, or null when the day is already
/// light enough. Keeps one task (the most important, plus anything high
/// priority that's due that day), moves the rest out over the next days, two
/// a day; keeps your two steadiest habits and rests the other build habits;
/// adds one recovery step.
DayAdjust? lightenDay({
  required String day,
  required WeekStrain strain,
  required List<Task> tasks, // open tasks on [day]
  required List<Habit> habits,
  required Map<String, String> logs, // habitId|date -> status
  required String today,
}) {
  final movable = [for (final t in tasks) if (t.repeat == null) t];
  movable.sort((a, b) {
    final p = a.priority.compareTo(b.priority);
    if (p != 0) return p;
    final due = (b.dueDate == day ? 1 : 0).compareTo(a.dueDate == day ? 1 : 0);
    return due != 0 ? due : (a.dueTime ?? '99').compareTo(b.dueTime ?? '99');
  });
  final keep = <Task>{if (movable.isNotEmpty) movable.first, for (final t in movable) if (t.priority == 1 && t.dueDate == day) t};
  final move = [for (final t in movable) if (!keep.contains(t)) t];

  final due = [for (final h in habits) if (h.kind == 'build' && h.perWeek == null && h.isDue(day, weekdayBit(day)) && logs['${h.id}|$day'] == null) h];
  double steady(Habit h) {
    var hit = 0;
    for (var i = 1; i <= 14; i++) {
      final s = logs['${h.id}|${addDays(today, -i)}'];
      if (s == 'done' || s == 'freeze') hit++;
    }
    return hit / 14;
  }

  due.sort((a, b) => steady(b).compareTo(steady(a)));
  final rest = due.length > 2 ? due.sublist(2) : const <Habit>[];

  if (move.isEmpty && rest.isEmpty) return null;
  final changes = <PlanChange>[
    for (final (i, t) in move.indexed)
      PlanChange.move(
        id: t.id,
        title: t.title,
        from: day,
        to: addDays(day, 1 + i ~/ 2),
        field: t.focusDate == day ? 'focus_date' : 'due_date',
        why: t.dueDate == day ? 'Due that day, but not urgent' : 'Not urgent',
      ),
    for (final h in rest) PlanChange.rest(id: h.id, title: h.name, date: day, why: 'One easy day off'),
    PlanChange.add(title: recoveryStep(strain.lead), date: day, why: 'Helps you recover'),
  ];
  final which = day == today ? 'today' : 'tomorrow';
  final kept = keep.isEmpty ? '' : ' You keep “${keep.first.title}”${keep.length > 1 ? ' and ${keep.length - 1} more' : ''}.';
  return DayAdjust(
    day: day,
    headline: 'A rough week. Want a lighter $which?',
    message: '${strain.reasons.take(2).join('. ')}. I can clear some room $which so you can catch up on rest.$kept',
    changes: changes,
  );
}

/// Reads the coach's AI answer (server action "coach-adjust") into changes,
/// checked against what's really on that day. Unknown ids are dropped.
DayAdjust? adjustFromJson(Map<String, dynamic> j, {required String day, required List<Task> tasks, required List<Habit> habits}) {
  final byTask = {for (final t in tasks) t.id: t};
  final byHabit = {for (final h in habits) h.id: h};
  final changes = <PlanChange>[];
  for (final m in (j['moves'] as List? ?? const [])) {
    if (m is! Map) continue;
    final t = byTask[m['task_id']];
    final later = (m['days_later'] as num?)?.toInt() ?? 0;
    if (t == null || t.repeat != null || later < 1 || later > 7 || changes.any((c) => c.id == t.id)) continue;
    changes.add(PlanChange.move(id: t.id, title: t.title, from: day, to: addDays(day, later), field: t.focusDate == day ? 'focus_date' : 'due_date', why: '${m['why'] ?? ''}'));
  }
  for (final r in (j['rests'] as List? ?? const [])) {
    if (r is! Map) continue;
    final h = byHabit[r['habit_id']];
    if (h == null || changes.any((c) => c.id == h.id)) continue;
    changes.add(PlanChange.rest(id: h.id, title: h.name, date: day, why: '${r['why'] ?? ''}'));
  }
  final add = '${j['add_task'] ?? ''}'.trim();
  if (add.isNotEmpty) changes.add(PlanChange.add(title: add.length > 120 ? add.substring(0, 120) : add, date: day, why: '${j['add_why'] ?? ''}'));
  if (changes.isEmpty) return null;
  return DayAdjust(day: day, headline: '${j['headline'] ?? 'A lighter day'}', message: '${j['message'] ?? ''}', changes: changes, byAi: true);
}
