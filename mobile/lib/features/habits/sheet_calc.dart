import 'dart:convert';

import '../../core/dates.dart';
import '../../data/models.dart';
import 'habit_calc.dart';
import 'habit_colors.dart';

/// Your own columns on habits ("Area", "Priority", "Cue"...).
class HabitProperty {
  HabitProperty({required this.id, required this.name, required this.type, required this.options, this.sortOrder = 0});
  HabitProperty.fromRow(Map<String, dynamic> r)
      : id = '${r['id']}',
        name = '${r['name']}',
        type = '${r['type']}',
        options = [for (final o in (r['options'] as List?) ?? const []) '$o'],
        sortOrder = (r['sort_order'] as num?)?.toInt() ?? 0;
  final String id, type; // text number select checkbox
  String name;
  List<String> options;
  final int sortOrder;
}

const propTypes = [
  (id: 'select', label: 'Choice', hint: 'Pick one from a list, like Health, Work, Mind'),
  (id: 'text', label: 'Text', hint: 'A short note, like the cue or reward'),
  (id: 'number', label: 'Number', hint: 'Like priority 1 to 5, or minutes'),
  (id: 'checkbox', label: 'Tick box', hint: 'Yes or no, like Key habit'),
];
const maxProperties = 8, maxOptions = 12, maxPropText = 60;

const habitTimes = [(id: 'any', label: 'Anytime', emoji: '🕐'), (id: 'morning', label: 'Morning', emoji: '🌅'), (id: 'afternoon', label: 'Afternoon', emoji: '☀️'), (id: 'evening', label: 'Evening', emoji: '🌙')];

/// "Health, Work, , health" -> ["Health", "Work"]: trimmed, no blanks or repeats, short.
List<String> cleanOptions(Iterable<String> raw) {
  final seen = <String>{};
  final out = <String>[];
  for (var s in raw) {
    s = s.trim();
    if (s.length > 24) s = s.substring(0, 24);
    if (s.isEmpty || !seen.add(s.toLowerCase())) continue;
    out.add(s);
  }
  return out.take(maxOptions).toList();
}

List<String> splitOptions(String raw) => cleanOptions(raw.split(RegExp(r'[,\n]')));

/// A habit's value for a column, or null when it has none (or it no longer fits).
Object? propValue(Habit h, HabitProperty p) {
  final v = h.props[p.id];
  if (v == null) return null;
  return switch (p.type) {
    'checkbox' => v == true,
    'number' => v is num && v.isFinite ? v : null,
    'select' => v is String && p.options.contains(v) ? v : null,
    _ => v is String && v.isNotEmpty ? v : null,
  };
}

/// Checks a value for a column: the value to store (null clears it), or an error.
({Object? value, String? error}) parsePropValue(HabitProperty p, Object? raw) {
  if (raw == null || raw == '') return (value: null, error: null);
  switch (p.type) {
    case 'checkbox':
      if (raw is! bool) return (value: null, error: 'Tick or untick it');
      return (value: raw ? true : null, error: null);
    case 'number':
      final n = raw is num ? raw : num.tryParse('$raw'.trim());
      if (n == null || !n.isFinite || n.abs() > 1e9) return (value: null, error: 'Type a number');
      return (value: (n * 100).round() / 100, error: null);
    case 'select':
      if (raw is! String || !p.options.contains(raw)) return (value: null, error: 'Pick one of the choices');
      return (value: raw, error: null);
    default:
      var t = '$raw'.trim();
      if (t.length > maxPropText) t = t.substring(0, maxPropText);
      return (value: t.isEmpty ? null : t, error: null);
  }
}

/// Compares two habits by a column, empty values last.
int Function(Habit, Habit) compareByProp(HabitProperty p) => (a, b) {
      final x = propValue(a, p), y = propValue(b, p);
      if (x == null || y == null) return x == y ? 0 : (x == null ? 1 : -1);
      if (p.type == 'select') return p.options.indexOf(x as String) - p.options.indexOf(y as String);
      if (p.type == 'number') return (x as num).compareTo(y as num);
      if (p.type == 'checkbox') return x == y ? 0 : (x == true ? -1 : 1);
      return '$x'.compareTo('$y');
    };

// ---------------------------------------------------------------- the sheet

/// The days a sheet shows: the Monday-to-Sunday week, or the calendar month, holding [anchor].
List<String> sheetDays(String range, String anchor) {
  if (range == 'month') {
    final first = monthStart(anchor);
    final last = addDays(nextMonthStart(anchor), -1);
    return [for (var d = first; d.compareTo(last) <= 0; d = addDays(d, 1)) d];
  }
  final monday = mondayOf(anchor);
  return [for (var i = 0; i < 7; i++) addDays(monday, i)];
}

String shiftAnchor(String range, String anchor, int by) {
  if (range == 'week') return addDays(anchor, 7 * by);
  final d = parseIso(anchor);
  return isoDate(DateTime.utc(d.year, d.month + by, 1));
}

/// Tapping a cell: empty -> done -> skipped -> empty. A freeze becomes done.
String? nextCellStatus(String? s) => s == null || s == 'freeze' ? 'done' : s == 'done' ? 'skip' : null;

typedef SheetCell = ({String date, String? status, bool due, bool locked});

class SheetRow {
  SheetRow(this.habit, this.cells, this.done, this.due, this.rate, this.streak);
  final Habit habit;
  final List<SheetCell> cells;
  final int done, due, streak;
  final int? rate;
}

List<SheetRow> sheetRows(List<Habit> habits, Map<String, Map<String, HabitLog>> logs, List<String> days, String today) => [
      for (final h in habits)
        () {
          final l = logs[h.id] ?? const <String, HabitLog>{};
          final cells = [
            for (final d in days)
              (date: d, status: l[d]?.status, due: h.isDue(d, weekdayBit(d)), locked: d.compareTo(today) > 0 || d.compareTo(h.startDate) < 0 || l[d]?.status == 'pause'),
          ];
          final t = habitTotals(h, l, days.first, days.last, today);
          return SheetRow(h, cells, t.done, t.due, t.rate, h.perWeek != null ? weeklyStreak(h, l, today) : currentStreak(h, l, today));
        }(),
    ];

typedef DayTotal = ({String date, int done, int due, int? rate});

List<DayTotal> dayTotals(List<SheetRow> rows, String today) {
  if (rows.isEmpty) return [];
  return [
    for (var i = 0; i < rows.first.cells.length; i++)
      () {
        var done = 0, due = 0;
        for (final r in rows) {
          final c = r.cells[i];
          if (c.status == 'done') done++;
          if (c.date.compareTo(today) > 0 || c.date.compareTo(r.habit.startDate) < 0 || !c.due || c.status == 'pause' || c.status == 'freeze') continue;
          if (c.date == today && c.status != 'done') continue;
          due++;
        }
        return (date: rows.first.cells[i].date, done: done, due: due, rate: due == 0 ? null : (done / due * 100).round().clamp(0, 100));
      }(),
  ];
}

List<SheetRow> sortRows(List<SheetRow> rows, String sort, List<HabitProperty> props) {
  final out = [...rows];
  if (sort == 'name') {
    out.sort((a, b) => a.habit.name.toLowerCase().compareTo(b.habit.name.toLowerCase()));
  } else if (sort == 'rate') {
    out.sort((a, b) => (b.rate ?? -1) != (a.rate ?? -1) ? (b.rate ?? -1).compareTo(a.rate ?? -1) : b.done.compareTo(a.done));
  } else if (sort == 'streak') {
    out.sort((a, b) => b.streak.compareTo(a.streak));
  } else if (sort.startsWith('prop:')) {
    final p = props.where((x) => x.id == sort.substring(5)).firstOrNull;
    if (p != null) {
      final cmp = compareByProp(p);
      out.sort((a, b) => cmp(a.habit, b.habit));
    }
  }
  return out;
}

typedef BoardGroup = ({String id, String label, String? emoji, List<Habit> habits});

/// The board's columns: habits grouped by today's status, time of day, kind, or a choice column.
List<BoardGroup> boardGroups(List<Habit> habits, Map<String, Map<String, HabitLog>> logs, String by, List<HabitProperty> props, String today) {
  if (by == 'time') return [for (final t in habitTimes) (id: t.id, label: t.label, emoji: t.emoji, habits: habits.where((h) => h.timeOfDay == t.id).toList())];
  if (by == 'kind') {
    return [
      (id: 'build', label: 'Build', emoji: '🌱', habits: habits.where((h) => h.kind == 'build').toList()),
      (id: 'quit', label: 'Quit', emoji: '🚫', habits: habits.where((h) => h.kind == 'quit').toList()),
    ];
  }
  if (by.startsWith('prop:')) {
    final p = props.where((x) => x.id == by.substring(5)).firstOrNull;
    if (p != null && (p.type == 'select' || p.type == 'checkbox')) {
      final choices = p.type == 'select' ? p.options : ['Yes'];
      String? valueOf(Habit h) {
        final v = propValue(h, p);
        return v == true ? 'Yes' : v is String ? v : null;
      }

      return [
        for (final o in choices) (id: o, label: o, emoji: null, habits: habits.where((h) => valueOf(h) == o).toList()),
        (id: '', label: p.type == 'checkbox' ? 'No' : 'No ${p.name.toLowerCase()}', emoji: null, habits: habits.where((h) => valueOf(h) == null).toList()),
      ];
    }
  }
  String? st(Habit h) => logs[h.id]?[today]?.status;
  final started = habits.where((h) => h.startDate.compareTo(today) <= 0).toList();
  return [
    (id: 'todo', label: 'To do', emoji: '⏳', habits: started.where((h) => h.isDue(today, weekdayBit(today)) && st(h) == null).toList()),
    (id: 'done', label: 'Done', emoji: '✅', habits: started.where((h) => st(h) == 'done').toList()),
    (id: 'skipped', label: 'Skipped or paused', emoji: '💤', habits: started.where((h) => const ['skip', 'pause', 'freeze'].contains(st(h))).toList()),
    (id: 'off', label: 'Not due today', emoji: '🗓️', habits: started.where((h) => !h.isDue(today, weekdayBit(today)) && st(h) == null).toList()),
  ];
}

// ---------------------------------------------------------------- sharing a setup

/// Packs habits (and their choice and tick-box columns) into a setup. Text
/// and number columns stay private, as do ticks, streaks and notes.
Map<String, dynamic> buildSetup(String title, String? by, List<Habit> habits, List<HabitProperty> props) {
  final cols = props.where((p) => p.type == 'select' || p.type == 'checkbox').take(maxProperties).toList();
  final t = title.trim();
  final b = (by ?? '').trim();
  return {
    'v': 1,
    'title': t.isEmpty ? 'My habits' : (t.length > 60 ? t.substring(0, 60) : t),
    'by': b.isEmpty ? null : (b.length > 40 ? b.substring(0, 40) : b),
    if (cols.isNotEmpty) 'cols': [for (final p in cols) {'n': p.name, 't': p.type, if (p.type == 'select') 'o': p.options}],
    'h': [
      for (final h in habits.take(30))
        {
          'n': h.name,
          'e': h.emoji,
          'k': h.kind,
          'd': h.days,
          'c': h.color,
          't': h.timeOfDay,
          'g': h.goalValue != null && h.goalValue != 0 && h.goalUnit != null ? [h.goalValue, h.goalUnit] : null,
          if (cols.any((c) => (c.type == 'checkbox' && h.props[c.id] == true) || (c.type == 'select' && h.props[c.id] is String && c.options.contains(h.props[c.id]))))
            'p': {
              for (final (i, c) in cols.indexed)
                if (c.type == 'checkbox' && h.props[c.id] == true)
                  '$i': true
                else if (c.type == 'select' && h.props[c.id] is String && c.options.contains(h.props[c.id]))
                  '$i': h.props[c.id],
            },
        },
    ],
  };
}

String encodeSetup(Map<String, dynamic> s) => base64Url.encode(utf8.encode(jsonEncode(s))).replaceAll('=', '');

String setupLink(String origin, Map<String, dynamic> s) => '$origin/habits/import#${encodeSetup(s)}';

/// Reads a code, or a whole link holding one. Null if it isn't a valid setup.
Map<String, dynamic>? decodeSetup(String input) {
  final raw = input.trim();
  final code = raw.contains('#')
      ? raw.substring(raw.lastIndexOf('#') + 1)
      : raw.contains('code=')
          ? Uri.decodeComponent(raw.split('code=')[1].split('&')[0])
          : raw;
  if (code.isEmpty || code.length > 12000 || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(code)) return null;
  try {
    final s = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(code))));
    if (s is! Map || s['v'] != 1) return null;
    final title = '${s['title'] ?? ''}'.trim();
    if (title.isEmpty || title.length > 60) return null;
    final hs = s['h'];
    if (hs is! List || hs.isEmpty || hs.length > 30) return null;
    final habits = <Map<String, dynamic>>[];
    for (final h in hs) {
      if (h is! Map) return null;
      final n = '${h['n'] ?? ''}'.trim();
      final d = h['d'];
      if (n.isEmpty || n.length > 60 || !const ['build', 'quit'].contains(h['k']) || d is! int || d < 1 || d > 127) return null;
      final g = h['g'];
      habits.add({
        'n': n,
        'e': h['e'] is String && (h['e'] as String).length <= 8 ? h['e'] : null,
        'k': h['k'],
        'd': d,
        'c': habitColorNames.contains(h['c']) ? h['c'] : null,
        't': const ['any', 'morning', 'afternoon', 'evening'].contains(h['t']) ? h['t'] : 'any',
        'g': g is List && g.length == 2 && g[0] is num && (g[0] as num) > 0 && (g[0] as num) <= 100000 && g[1] is String && '${g[1]}'.trim().isNotEmpty ? [g[0], '${g[1]}'.trim()] : null,
        'p': h['p'] is Map ? Map<String, dynamic>.from(h['p'] as Map) : null,
      });
    }
    final cols = <Map<String, dynamic>>[];
    if (s['cols'] is List) {
      for (final c in (s['cols'] as List).take(maxProperties)) {
        if (c is! Map || !const ['select', 'checkbox'].contains(c['t'])) return null;
        final n = '${c['n'] ?? ''}'.trim();
        if (n.isEmpty || n.length > 30) return null;
        cols.add({'n': n, 't': c['t'], 'o': c['t'] == 'select' ? cleanOptions([for (final o in (c['o'] as List?) ?? const []) '$o']) : null});
      }
    }
    final by = '${s['by'] ?? ''}'.trim();
    return {'v': 1, 'title': title, 'by': by.isEmpty ? null : by, 'cols': cols, 'h': habits};
  } catch (_) {
    return null;
  }
}
