import 'dart:convert';

import '../../data/api.dart';

/// Exports and backups, the same files as the website's Settings > Your data:
/// "Everything (JSON)" is the backup, Markdown has your writing, and CSV files
/// open in any spreadsheet. Restoring adds back what's missing and never
/// overwrites.
const exportTables = [
  'profiles', 'user_settings', 'daily_entries', 'tasks', 'accounts', 'transactions', 'budgets', 'recurring_rules', 'fitness_goals', 'workout_logs', //
  'habit_challenges', 'habit_properties', 'habits', 'habit_logs', 'weekly_reviews', 'coach_plans', 'experiments', 'experiment_logs', 'trackers', //
  'tracker_entries', 'life_items', 'people', 'meals', 'drinks', 'fasts', 'grocery_items', 'pantry_items', 'time_entries', 'goals', 'key_results', //
  'savings_goals', 'debts', 'assets', 'net_worth_snapshots', 'books', 'reading_logs', 'courses', 'skills', 'skill_practice', 'media_items', 'trips', //
  'packing_items', 'places', 'possessions', 'interactions', 'favors', 'households', 'household_members', 'household_items', 'notes', 'projects', //
  'time_goals', 'exams', 'exam_subjects', 'exam_chapters', 'study_sessions', 'synced_workouts', 'synced_vitals', 'checkin_freezes',
];

/// What a restore puts back, parents before the rows that point at them.
const restoreTables = [
  'accounts', 'recurring_rules', 'trips', 'transactions', 'budgets', 'daily_entries', 'checkin_freezes', 'goals', 'key_results', 'time_goals', //
  'projects', 'tasks', 'notes', 'time_entries', 'habit_challenges', 'habit_properties', 'habits', 'habit_logs', 'fitness_goals', 'workout_logs', //
  'weekly_reviews', 'coach_plans', 'experiments', 'experiment_logs', 'trackers', 'tracker_entries', 'life_items', 'people', 'interactions', 'favors', //
  'meals', 'drinks', 'fasts', 'grocery_items', 'pantry_items', 'savings_goals', 'debts', 'assets', 'net_worth_snapshots', 'books', 'reading_logs', //
  'courses', 'skills', 'skill_practice', 'media_items', 'packing_items', 'places', 'possessions', 'exams', 'exam_subjects', 'exam_chapters', 'study_sessions',
];

const conflictKeys = {
  'weekly_reviews': 'user_id,week_end',
  'coach_plans': 'user_id,week_start',
  'experiment_logs': 'experiment_id,log_date',
  'tracker_entries': 'tracker_id,entry_date',
  'net_worth_snapshots': 'user_id,month',
  'time_goals': 'user_id,label',
};

const csvChoices = {
  'daily_entries': 'Check-ins',
  'transactions': 'Transactions',
  'tasks': 'Tasks',
  'habits': 'Habits',
  'habit_logs': 'Habit log',
  'workout_logs': 'Workouts',
  'meals': 'Meals',
  'drinks': 'Caffeine and alcohol',
  'time_entries': 'Time tracked',
  'projects': 'Projects',
  'notes': 'Notes',
  'goals': 'Goals',
};

typedef Rec = Map<String, dynamic>;

/// Every row of a table, a page at a time (the server sends at most 1000).
Future<List<Rec>> allRows(String table) async {
  const page = 1000;
  final out = <Rec>[];
  for (var from = 0;; from += page) {
    final rows = await Rows.instance.list(table, limit: page, offset: from);
    out.addAll(rows);
    if (rows.length < page) return out;
  }
}

Future<String> exportJson({String? email}) async {
  final out = <String, dynamic>{'app': 'personal-os', 'backup_version': 1, 'exported_at': DateTime.now().toUtc().toIso8601String(), 'email': ?email};
  for (final t in exportTables) {
    try {
      out[t] = await allRows(t);
    } catch (_) {
      out[t] = <Rec>[]; // a table this account can't read (or the demo doesn't have)
    }
  }
  return const JsonEncoder.withIndent('  ').convert(out);
}

String toCsv(List<Rec> rows) {
  if (rows.isEmpty) return '';
  final cols = rows.first.keys.where((c) => c != 'user_id').toList();
  String esc(Object? v) {
    if (v == null) return '';
    var s = v is List ? v.join(';') : v is Map ? jsonEncode(v) : '$v';
    // Stop spreadsheet apps from running cell contents as formulas.
    if (RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s";
    return RegExp(r'[",\n\r]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return [cols.join(','), for (final r in rows) cols.map((c) => esc(r[c])).join(',')].join('\n');
}

Future<String> exportCsv(String table) async => '﻿${toCsv(await allRows(table))}';

String _line(Object? s) => '${s ?? ''}'.replaceAll('\r\n', '\n').trim();
num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;
String _n(Object? v) {
  final x = _num(v);
  return x == x.roundToDouble() ? '${x.round()}' : '$x';
}

/// Journal, notes, open tasks and goals as one Markdown file.
String toMarkdown({required String name, required String exportedAt, required List<Rec> entries, required List<Rec> notes, required List<Rec> tasks, required List<Rec> projects, required List<Rec> goals, required List<Rec> krs}) {
  final out = <String>['# SelfStacker export', '', '${name.isNotEmpty ? '$name · ' : ''}exported ${exportedAt.substring(0, 10)}', ''];

  if (goals.isNotEmpty) {
    out.addAll(['## Goals', '']);
    for (final g in goals) {
      out.addAll(['### ${g['title']}${g['status'] != 'active' ? ' (${g['status']})' : ''}', '']);
      out.add(['Area: ${g['area']}', if (g['target_date'] != null) 'By: ${g['target_date']}'].join(' · '));
      if (_line(g['why']).isNotEmpty) out.addAll(['', '> ${_line(g['why'])}']);
      final mine = krs.where((k) => k['goal_id'] == g['id']).toList();
      if (mine.isNotEmpty) {
        out.add('');
        for (final k in mine) {
          out.add('- ${k['title']}: ${_n(k['current_value'])}${k['unit'] != null ? ' ${k['unit']}' : ''} (from ${_n(k['start_value'])} to ${_n(k['target_value'])})');
        }
      }
      out.add('');
    }
  }

  final open = tasks.where((t) => t['deleted_at'] == null && t['status'] != 'completed' && t['status'] != 'cancelled').toList();
  if (open.isNotEmpty) {
    out.addAll(['## Open tasks', '']);
    final names = {for (final p in projects) p['id']: '${p['name']}'};
    final by = <Object?, List<Rec>>{};
    for (final t in open) {
      (by[t['project_id']] ??= []).add(t);
    }
    final keys = by.keys.toList()..sort((a, b) => a == null ? -1 : b == null ? 1 : (names[a] ?? '').compareTo(names[b] ?? ''));
    const pri = {1: ' !high', 2: '', 3: ' !low', 4: ' !someday'};
    for (final k in keys) {
      out.addAll(['### ${k == null ? 'Inbox' : names[k] ?? 'Project'}', '']);
      for (final t in by[k]!) {
        final time = t['due_time'] == null ? '' : ' ${'${t['due_time']}'.substring(0, 5)}';
        final due = t['due_date'] == null ? '' : ' (due ${t['due_date']}$time)';
        final tags = ((t['tags'] as List?) ?? const []).map((x) => ' #$x').join();
        out.add('${t['parent_id'] != null ? '  ' : ''}- [ ] ${t['title']}$due${pri[_num(t['priority']).toInt()] ?? ''}$tags');
      }
      out.add('');
    }
  }

  final live = notes.where((n) => n['archived'] != true).toList();
  if (live.isNotEmpty) {
    out.addAll(['## Notes', '']);
    for (final n in live) {
      out.addAll(['### ${_line(n['title']).isEmpty ? 'Untitled note' : _line(n['title'])}', '']);
      final labels = (n['labels'] as List?) ?? const [];
      if (labels.isNotEmpty) out.addAll([labels.map((l) => '#${'$l'.replaceAll(RegExp(r'\s+'), '-')}').join(' '), '']);
      if (_line(n['body']).isNotEmpty) out.addAll([_line(n['body']), '']);
      final items = (n['items'] as List?) ?? const [];
      if (items.isNotEmpty) {
        for (final i in items) {
          out.add('- [${i['done'] == true ? 'x' : ' '}] ${i['text']}');
        }
        out.add('');
      }
    }
  }

  final days = entries
      .where((e) => [e['went_well'], e['grateful_for'], e['could_improve'], e['note'], e['top_focus']].any((v) => _line(v).isNotEmpty) || e['mood'] != null)
      .toList()
    ..sort((a, b) => '${b['entry_date']}'.compareTo('${a['entry_date']}'));
  if (days.isNotEmpty) {
    out.addAll(['## Journal', '']);
    for (final e in days) {
      out.addAll(['### ${e['entry_date']}', '']);
      final scores = [if (e['mood'] != null) 'Mood ${e['mood']}/5', if (e['energy'] != null) 'Energy ${e['energy']}/5', if (e['stress'] != null) 'Stress ${e['stress']}/5'].join(' · ');
      if (scores.isNotEmpty) out.addAll([scores, '']);
      void part(String label, Object? v) {
        if (_line(v).isNotEmpty) out.addAll(['**$label**', '', _line(v), '']);
      }

      part('What went well', e['went_well']);
      part('Grateful for', e['grateful_for']);
      part('Do differently', e['could_improve']);
      part('Focus for tomorrow', e['top_focus']);
      part('Notes', e['note']);
    }
  }

  return '${out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trimRight()}\n';
}

Future<String> exportMarkdown() async {
  final r = await Future.wait([
    Rows.instance.list('profiles'),
    allRows('daily_entries'),
    allRows('notes'),
    allRows('tasks'),
    allRows('projects'),
    allRows('goals'),
    allRows('key_results'),
  ]);
  return toMarkdown(
    name: r[0].isEmpty ? '' : '${r[0].first['display_name'] ?? ''}',
    exportedAt: DateTime.now().toUtc().toIso8601String(),
    entries: r[1],
    notes: r[2],
    tasks: r[3],
    projects: r[4],
    goals: r[5],
    krs: r[6],
  );
}

/// Orders rows so each one's parent_id row comes before it.
List<Rec> parentsFirst(List<Rec> rows) {
  final ids = {for (final r in rows) r['id']};
  final placed = <Object?>{};
  final out = <Rec>[];
  var left = rows;
  while (left.isNotEmpty) {
    final next = <Rec>[];
    for (final r in left) {
      final p = r['parent_id'];
      if (p == null || !ids.contains(p) || placed.contains(p)) {
        out.add(r);
        placed.add(r['id']);
      } else {
        next.add(r);
      }
    }
    if (next.length == left.length) {
      out.addAll(next);
      break;
    }
    left = next;
  }
  return out;
}

class RestorePlan {
  RestorePlan(this.exportedAt, this.tables);
  final String exportedAt;
  final List<(String, List<Rec>)> tables;
  int get total => tables.fold(0, (s, t) => s + t.$2.length);
}

/// Reads a backup file. Null when it isn't one.
RestorePlan? readBackup(String text) {
  Object? json;
  try {
    json = jsonDecode(text);
  } catch (_) {
    return null;
  }
  if (json is! Map) return null;
  final m = json;
  if (m['exported_at'] is! String || !restoreTables.any((t) => m[t] is List)) return null;
  final tables = <(String, List<Rec>)>[];
  for (final t in restoreTables) {
    var rows = ((m[t] as List?) ?? const []).whereType<Map>().map((r) => Map<String, dynamic>.from(r)).toList();
    if (t == 'study_sessions') rows = rows.where((r) => r['ended_at'] != null).toList();
    if (t == 'projects' || t == 'tasks') rows = parentsFirst(rows);
    if (rows.isNotEmpty) tables.add((t, rows));
  }
  return RestorePlan(m['exported_at'] as String, tables);
}

/// Adds back what's missing. Calls [progress] with rows done so far.
Future<({int added, int skipped, int failed})> restore(RestorePlan plan, void Function(int done) progress) async {
  var added = 0, skipped = 0, failed = 0, done = 0;
  for (final (table, rows) in plan.tables) {
    final key = conflictKeys[table] ?? 'id';
    for (var i = 0; i < rows.length; i += 200) {
      final batch = [for (final r in rows.sublist(i, (i + 200).clamp(0, rows.length))) {...r}..remove('user_id')];
      try {
        final n = await Rows.instance.addMissing(table, batch, onConflict: key);
        added += n;
        skipped += batch.length - n;
      } catch (_) {
        // One bad row fails the batch, so try them one by one to keep the good ones.
        for (final r in batch) {
          try {
            final n = await Rows.instance.addMissing(table, [r], onConflict: key);
            n > 0 ? added++ : skipped++;
          } catch (e) {
            '$e'.contains('23505') ? skipped++ : failed++;
          }
        }
      }
      done += batch.length;
      progress(done);
    }
  }
  return (added: added, skipped: skipped, failed: failed);
}
