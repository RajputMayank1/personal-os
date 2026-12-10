// A Dart port of src/lib/capture/parse.ts: one typed line, filed in the right
// place. Keep the two in step.
//
//   "Spend 450 coffee #food"            → expense ₹450, Food
//   "Submit report tomorrow 5pm !high"  → task due tomorrow 17:00, high priority
//   "note: gift ideas for Riya #ideas"  → a note labelled "ideas"
//   "ran 5k, slept 7h, mood 4"          → Quick log (workout, sleep, mood)
//   "Call the bank"                     → a task in your inbox

import '../../core/dates.dart';
import '../../core/money.dart';
import '../quicklog/parse.dart';

RegExp _re(String s, {bool cs = false}) => RegExp(s, caseSensitive: cs, unicode: true);
String _tidy(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String _slug(String s) => s.toLowerCase().replaceAll(_re(r'[^\p{L}\p{N}]+'), '');

sealed class Capture {}

class TaskCapture extends Capture {
  TaskCapture({required this.title, this.dueDate, this.dueTime, this.priority = 2, this.repeat, this.tags = const [], this.projectId, this.project});
  final String title;
  final String? dueDate, dueTime, repeat, projectId, project;
  final int priority;
  final List<String> tags;
}

class MoneyCapture extends Capture {
  MoneyCapture({required this.type, required this.amount, required this.category, required this.description, required this.tags, required this.date});
  final String type; // expense or income
  final num amount;
  final String category, description, date;
  final List<String> tags;
}

class NoteCapture extends Capture {
  NoteCapture({this.title, required this.body, this.labels = const []});
  final String? title;
  final String body;
  final List<String> labels;
}

class LogCapture extends Capture {
  LogCapture(this.items);
  final List<LogItem> items;
}

class CaptureContext {
  const CaptureContext({required this.today, this.habits = const [], this.projects = const []});
  final String today;
  final List<HabitRef> habits;
  final List<(String, String)> projects; // id, name
}

({String rest, List<String> tags}) takeTags(String text) {
  final tags = <String>[];
  final rest = text.replaceAllMapped(_re(r'(^|\s)#([\p{L}\p{N}_-]{1,30})(?=\s|$|[,.;!?])'), (m) {
    final t = m[2]!.toLowerCase();
    if (!tags.contains(t) && tags.length < 10) tags.add(t);
    return m[1]!;
  });
  return (rest: _tidy(rest), tags: tags);
}

({String rest, int? priority}) takePriority(String text) {
  int? priority;
  const words = {'high': 1, 'h': 1, 'urgent': 1, 'top': 1, '1': 1, 'medium': 2, 'med': 2, 'm': 2, 'normal': 2, '2': 2, 'low': 3, 'l': 3, '3': 3, 'someday': 4, '4': 4};
  String once(String s, RegExp re, String Function(Match) f) {
    final m = re.firstMatch(s);
    return m == null ? s : s.replaceRange(m.start, m.end, f(m));
  }

  var rest = once(text, _re(r'(^|\s)!(high|h|urgent|top|medium|med|m|normal|low|l|someday|[1-4])(?=\s|$)'), (m) {
    priority = words[m[2]!.toLowerCase()];
    return m[1]!;
  });
  if (priority == null) {
    rest = once(rest, _re(r'(^|\s)(!{1,3})(?=\s|$)'), (m) {
      priority = 1;
      return m[1]!;
    });
  }
  if (priority == null) {
    rest = once(rest, _re(r'(^|\s)p([1-4])(?=\s|$)'), (m) {
      priority = int.parse(m[2]!);
      return m[1]!;
    });
  }
  return (rest: _tidy(rest), priority: priority);
}

const _weekdays = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
const _wd = r'(sun|mon|tue|tues|wed|thu|thur|thurs|fri|sat)(?:day|nesday|sday|rsday|urday)?';
const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
const _mon = r'(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*';
int _dow(String d) => parseIso(d).weekday % 7;
int _wdIndex(String w) => _weekdays.indexWhere((x) => x.startsWith(w.toLowerCase().substring(0, 3)));

String _nextWeekday(String today, int target, [bool skipThisWeek = false]) {
  var diff = (target - _dow(today) + 7) % 7;
  if (diff == 0) diff = 7;
  if (skipThisWeek && diff < 7) diff += 7;
  return addDays(today, diff);
}

String? _makeDate(String today, int day, int month, [int? year]) {
  if (!(day >= 1 && day <= 31 && month >= 1 && month <= 12)) return null;
  var y = year ?? int.parse(today.substring(0, 4));
  if (y < 100) y += 2000;
  final d = DateTime.utc(y, month, day);
  if (d.day != day) return null;
  final iso = isoDate(d);
  if (year == null && iso.compareTo(today) < 0) return _makeDate(today, day, month, y + 1);
  return iso;
}

({String rest, String? date, String? repeat}) takeDate(String text, String today) {
  String? date;
  String? repeat;
  var rest = ' $text ';
  void take(RegExp re, void Function(Match m) fn, {bool every = false}) {
    if (date != null && !every) return;
    final m = re.firstMatch(rest);
    if (m == null) return;
    fn(m);
    rest = rest.replaceFirst(m[0]!, ' ');
  }

  take(_re(r'\s(?:every\s*day|daily|everyday)(?=\s)'), (_) => repeat = 'daily', every: true);
  if (repeat == null) take(_re(r'\s(?:every\s*weekday|weekdays)(?=\s)'), (_) => repeat = 'weekdays', every: true);
  if (repeat == null) {
    take(_re('\\severy\\s+$_wd(?=\\s)'), (m) {
      repeat = 'weekly';
      date = _nextWeekday(addDays(today, -1), _wdIndex(m[1]!));
    }, every: true);
  }
  if (repeat == null) take(_re(r'\s(?:every\s*week|weekly)(?=\s)'), (_) => repeat = 'weekly', every: true);
  if (repeat == null) take(_re(r'\s(?:every\s*month|monthly)(?=\s)'), (_) => repeat = 'monthly', every: true);

  take(_re(r'\s(?:on\s+|by\s+|due\s+)?(?:day after tomorrow|parso)(?=\s)'), (_) => date = addDays(today, 2));
  take(_re(r'\s(?:on\s+|by\s+|due\s+)?(?:tomorrow|tmrw|tmr|tomo|kal)(?=\s)'), (_) => date = addDays(today, 1));
  take(_re(r'\s(?:on\s+|by\s+|due\s+)?(?:today|tonight|aaj)(?=\s)'), (_) => date = today);
  take(_re(r'\s(?:on\s+|by\s+|due\s+)?yesterday(?=\s)'), (_) => date = addDays(today, -1));
  take(_re(r'\sin\s+(\d{1,3}|a|an|one|two|three)\s+(day|days|week|weeks|month|months)(?=\s)'), (m) {
    final n = const {'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3}[m[1]!.toLowerCase()] ?? int.parse(m[1]!);
    final unit = m[2]!.toLowerCase();
    if (unit.startsWith('day')) {
      date = addDays(today, n);
    } else if (unit.startsWith('week')) {
      date = addDays(today, n * 7);
    } else {
      final d = parseIso(today);
      date = isoDate(DateTime.utc(d.year, d.month + n, d.day));
    }
  });
  take(_re(r'\s(?:by\s+)?next\s+week(?=\s)'), (_) => date = _nextWeekday(today, 1));
  take(_re(r'\s(?:by\s+)?(?:this\s+)?weekend(?=\s)'), (_) => date = _dow(today) == 6 ? today : _nextWeekday(today, 6));
  take(_re('\\s(?:on\\s+|by\\s+|due\\s+)?next\\s+$_wd(?=\\s)'), (m) => date = _nextWeekday(today, _wdIndex(m[1]!), true));
  take(_re('\\s(?:on\\s+|by\\s+|due\\s+|this\\s+)?$_wd(?=\\s)'), (m) => date = _nextWeekday(today, _wdIndex(m[1]!)));
  take(_re(r'\s(\d{4})-(\d{2})-(\d{2})(?=\s)'), (m) => date = _makeDate(today, int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!)));
  take(_re('\\s(?:on\\s+|by\\s+|due\\s+)?(\\d{1,2})(?:st|nd|rd|th)?\\s+$_mon(?:\\s+(\\d{4}))?(?=\\s)'),
      (m) => date = _makeDate(today, int.parse(m[1]!), _months.indexOf(m[2]!.substring(0, 3).toLowerCase()) + 1, m[3] == null ? null : int.parse(m[3]!)));
  take(_re('\\s(?:on\\s+|by\\s+|due\\s+)?$_mon\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(\\d{4}))?(?=\\s)'),
      (m) => date = _makeDate(today, int.parse(m[2]!), _months.indexOf(m[1]!.substring(0, 3).toLowerCase()) + 1, m[3] == null ? null : int.parse(m[3]!)));
  // Day first, as written in India: 12/1 is 12 January.
  take(_re(r'\s(?:on\s+|by\s+|due\s+)?(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?(?=\s)'), (m) => date = _makeDate(today, int.parse(m[1]!), int.parse(m[2]!), m[3] == null ? null : int.parse(m[3]!)));

  return (rest: _tidy(rest), date: date, repeat: repeat);
}

({String rest, String? time}) takeTime(String text) {
  final rest = ' $text ';
  String fmt(int h, int m) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  final tries = <(RegExp, String? Function(Match))>[
    (_re(r'\s(?:at\s+|by\s+|@\s*)?(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)(?=\s)'), (m) {
      var h = int.parse(m[1]!);
      final min = int.parse(m[2] ?? '0');
      if (h < 1 || h > 12 || min > 59) return null;
      final ap = m[3]!.toLowerCase();
      if (ap == 'pm' && h < 12) h += 12;
      if (ap == 'am' && h == 12) h = 0;
      return fmt(h, min);
    }),
    (_re(r'\s(?:at\s+|by\s+|@\s*)?([01]?\d|2[0-3]):([0-5]\d)(?=\s)'), (m) => fmt(int.parse(m[1]!), int.parse(m[2]!))),
    (_re(r'\s(?:at|@)\s*(\d{1,2})(?=\s)'), (m) {
      final h = int.parse(m[1]!);
      if (h < 1 || h > 12) return null;
      return fmt(h <= 6 ? h + 12 : h, 0);
    }),
    (_re(r'\s(?:at\s+)?noon(?=\s)'), (_) => '12:00'),
    (_re(r'\s(?:in the |this )?morning(?=\s)'), (_) => '09:00'),
    (_re(r'\s(?:in the |this )?afternoon(?=\s)'), (_) => '14:00'),
    (_re(r'\s(?:in the |this )?evening(?=\s)'), (_) => '18:00'),
  ];
  for (final (re, fn) in tries) {
    final m = re.firstMatch(rest);
    if (m == null) continue;
    final t = fn(m);
    if (t == null) continue;
    return (rest: _tidy(rest.replaceFirst(m[0]!, ' ')), time: t);
  }
  return (rest: _tidy(rest), time: null);
}

final _notePrefix = _re(r'^(?:note|idea|ideas|thought|n)\s*:\s*');
final _taskPrefix = _re(r"^(?:task|todo|to-do|to do|t|remind me to|reminder|don'?t forget to)\s*:?\s+");
final _moneyStart = _re(r'^(?:spend|spent|paid|pay|bought|expense|kharcha|-\s*(?=[\d₹]))|^(?:earned|income|received|got paid|salary|\+\s*(?=[\d₹]))');

({String? category, List<String> tags}) _categoryFromTags(List<String> tags, List<String> list) {
  for (final t in tags) {
    final hit = list.where((c) => _slug(c) == _slug(t) || (_slug(c).endsWith('income') && _slug(t) == _slug(c).replaceAll('income', ''))).firstOrNull;
    if (hit != null) return (category: hit, tags: tags.where((x) => x != t).toList());
  }
  return (category: null, tags: tags);
}

MoneyCapture _money(LogItem m, List<String> tags, String date) {
  final c = _categoryFromTags(tags, m.kind == 'expense' ? expenseCategories : incomeCategories);
  return MoneyCapture(type: m.kind, amount: m.amount!, category: c.category ?? m.category ?? 'Other', description: m.text ?? '', tags: c.tags, date: date);
}

/// Works out what a captured line is and where it goes.
Capture? parseCapture(String input, CaptureContext ctx) {
  final raw = _tidy(input.length > 2000 ? input.substring(0, 2000) : input);
  if (raw.length < 2) return null;

  if (_notePrefix.hasMatch(raw)) {
    final t = takeTags(input.trim().replaceFirst(_notePrefix, ''));
    final lines = t.rest.split('\n');
    final title = lines.length > 1 ? _tidy(lines.first) : null;
    final body = (lines.length > 1 ? lines.skip(1).join('\n') : t.rest).trim();
    if (body.isEmpty && (title == null || title.isEmpty)) return null;
    return NoteCapture(title: title == null ? null : (title.length > 120 ? title.substring(0, 120) : title), body: body.isNotEmpty ? body : title ?? '', labels: t.tags);
  }

  final tg = takeTags(raw);
  final noTags = tg.rest;
  final tags = tg.tags;
  final forcedTask = _taskPrefix.hasMatch(noTags);
  final moneyFirst = !forcedTask && _moneyStart.hasMatch(noTags) && RegExp(r'\d').hasMatch(noTags);

  if (moneyFirst) {
    final d = takeDate(noTags, ctx.today);
    final r = parseLog(d.rest);
    final m = r.items.length == 1 ? r.items.first : null;
    if (m != null && (m.kind == 'expense' || m.kind == 'income')) {
      final when = d.date != null && d.date!.compareTo(ctx.today) <= 0 ? d.date! : ctx.today;
      return _money(m, tags, when);
    }
  }

  final p = takePriority(noTags.replaceFirst(_taskPrefix, ''));
  final d = takeDate(p.rest, ctx.today);
  final t = takeTime(d.rest);
  final looksLikeTask = forcedTask || p.priority != null || (d.date != null && d.date!.compareTo(ctx.today) >= 0) || d.repeat != null || t.time != null;

  if (!looksLikeTask) {
    final r = parseLog(noTags, habits: ctx.habits);
    if (r.items.isNotEmpty && r.unknown.isEmpty) {
      final only = r.items.length == 1 ? r.items.first : null;
      if (only != null && (only.kind == 'expense' || only.kind == 'income')) return _money(only, tags, ctx.today);
      if (only?.kind == 'task') return _task(only!.text ?? noTags, null, null, null, null, tags, ctx);
      return LogCapture(r.items);
    }
  }

  final title = t.rest.replaceFirst(_re(r'^(?:to\s+)'), '').replaceFirst(_re(r'\s+(?:on|at|by|due)$'), '');
  if (title.isEmpty) return null;
  final due = d.date != null && d.date!.compareTo(ctx.today) >= 0 ? d.date : (t.time != null ? ctx.today : null);
  return _task(title, due, t.time, p.priority, d.repeat, tags, ctx);
}

TaskCapture _task(String title, String? due, String? time, int? priority, String? repeat, List<String> tags, CaptureContext ctx) {
  (String, String)? project;
  var rest = tags;
  for (final tg in tags) {
    final hit = ctx.projects.where((pr) => _slug(pr.$2) == _slug(tg)).firstOrNull;
    if (hit != null) {
      project = hit;
      rest = tags.where((x) => x != tg).toList();
      break;
    }
  }
  final t = _cap(_tidy(title));
  return TaskCapture(
    title: t.length > 200 ? t.substring(0, 200) : t,
    dueDate: due ?? (repeat != null ? ctx.today : null),
    dueTime: time,
    priority: priority ?? 2,
    repeat: repeat,
    tags: rest,
    projectId: project?.$1,
    project: project?.$2,
  );
}

/// A one-line summary of where a capture will go.
String describeCapture(Capture c, String Function(num) money, String today) {
  String hashes(List<String> t) => t.map((x) => '#$x').join(' ');
  switch (c) {
    case TaskCapture():
      String? when;
      if (c.dueDate != null) {
        final d = parseIso(c.dueDate!);
        when = c.dueDate == today ? 'today' : c.dueDate == addDays(today, 1) ? 'tomorrow' : '${weekdayShort[d.weekday % 7]} ${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
      }
      final bits = [
        if (c.project != null) 'in ${c.project}' else if (c.dueDate == null) 'to your inbox',
        if (when != null) 'due $when${c.dueTime != null ? ' at ${c.dueTime}' : ''}',
        if (c.repeat != null) 'repeats ${c.repeat == 'weekdays' ? 'on weekdays' : c.repeat}',
        if (c.priority == 1) 'high priority' else if (c.priority == 3) 'low priority' else if (c.priority == 4) 'someday',
        if (c.tags.isNotEmpty) hashes(c.tags),
      ];
      return 'Task: ${c.title}${bits.isEmpty ? '' : ' · ${bits.join(' · ')}'}';
    case MoneyCapture():
      return '${c.type == 'expense' ? 'Spent' : 'Earned'} ${money(c.amount)} · ${c.category}${c.description.isNotEmpty ? ' · ${c.description}' : ''}${c.date != today ? ' · ${c.date}' : ''}${c.tags.isNotEmpty ? ' · ${hashes(c.tags)}' : ''}';
    case NoteCapture():
      final b = c.body.length > 60 ? c.body.substring(0, 60) : c.body;
      return 'Note: ${c.title ?? b}${c.labels.isNotEmpty ? ' · ${hashes(c.labels)}' : ''}';
    case LogCapture():
      return 'Log ${c.items.length} ${c.items.length == 1 ? 'thing' : 'things'}: ${c.items.map((i) => i.kind).join(', ')}';
  }
}
