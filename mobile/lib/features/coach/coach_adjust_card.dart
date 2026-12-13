import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../pro/pro_gate.dart';
import 'coach_adjust.dart';

/// The coach that acts. After a rough week it offers to lighten today (in
/// the morning) or tomorrow: you see each change, untick any you don't
/// want, and apply them in one tap. Applied changes can be undone the same
/// day. Shown on Today and on the Coach page; hidden when the week was fine
/// or the day is already light.
class CoachAdjustCard extends StatefulWidget {
  const CoachAdjustCard({super.key, this.onChanged});

  /// Called after changes are applied or undone, so the page can reload.
  final VoidCallback? onChanged;

  @override
  State<CoachAdjustCard> createState() => _CoachAdjustCardState();
}

class _CoachAdjustCardState extends State<CoachAdjustCard> {
  DayAdjust? _offer;
  List<PlanChange>? _applied;
  final _off = <int>{};
  bool _busy = false, _hidden = true;
  late final String _today = todayIso();
  late final String _day = adjustDay(AppClock.now(), _today);

  String get _key => 'coach-adjust:$_day';
  String get _aiKey => 'coach-adjust-ai:$_day';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      if (saved == 'dismissed') return;
      if (saved != null) {
        final list = [for (final j in jsonDecode(saved) as List) PlanChange.fromJson(Map<String, dynamic>.from(j as Map))].whereType<PlanChange>().toList();
        if (mounted) {
          setState(() {
            _applied = list;
            _hidden = false;
          });
        }
        return;
      }
      final api = Api.instance;
      final from = addDays(_today, -14);
      final r = await Future.wait([api.entries(from, _today), api.goals(), api.habits(), api.habitLogs(from, _day), api.openTasks()]);
      final entries = {for (final e in r[0] as List<DailyEntry>) e.date: e};
      final habits = r[2] as List<Habit>;
      final logs = {for (final l in r[3] as List<HabitLog>) '${l.habitId}|${l.date}': l.status};
      final strain = weekStrain(today: _today, entries: entries, goals: r[1] as Goals, habits: habits, logs: logs);
      if (!strain.rough) return;
      final tasks = tasksOn(r[4] as List<Task>, _day);
      final rules = lightenDay(day: _day, strain: strain, tasks: tasks, habits: habits, logs: logs, today: _today);
      if (rules == null) return; // the day is already light
      if (mounted) {
        setState(() {
          _offer = rules;
          _hidden = false;
        });
      }
      // With Pro and AI the coach picks the changes itself, once a day.
      if (Pro.pro && Pro.ai) {
        final ai = await _askAi(prefs, strain, tasks, habits, logs);
        if (ai != null && mounted && _applied == null) {
          setState(() {
            _offer = ai;
            _off.clear();
          });
        }
      }
    } catch (_) {}
  }

  Future<DayAdjust?> _askAi(SharedPreferences prefs, WeekStrain strain, List<Task> tasks, List<Habit> habits, Map<String, String> logs) async {
    Map<String, dynamic>? answer;
    final cached = prefs.getString(_aiKey);
    if (cached != null) {
      answer = Map<String, dynamic>.from(jsonDecode(cached) as Map);
    } else {
      int streak(Habit h) {
        var n = 0;
        for (var d = addDays(_today, -1); n < 60; d = addDays(d, -1)) {
          final s = logs['${h.id}|$d'];
          if (s == 'done' || s == 'freeze' || s == 'pause') {
            n++;
          } else if (h.isDue(d, weekdayBit(d))) {
            break;
          }
          if (d.compareTo(h.startDate) <= 0) break;
        }
        return n;
      }

      final due = [
        for (final h in habits)
          if (h.kind == 'build' && h.perWeek == null && h.isDue(_day, weekdayBit(_day)) && logs['${h.id}|$_day'] == null) h,
      ];
      final r = await Server.call('coach-adjust', {
        'day': _day,
        'which': _day == _today ? 'today' : 'tomorrow',
        'facts': strain.facts,
        'reasons': strain.reasons,
        'tasks': [
          for (final t in tasks.take(20)) {'id': t.id, 'title': t.title, 'priority': t.priority, 'due_that_day': t.dueDate == _day, 'time': t.dueTime, 'repeats': t.repeat != null},
        ],
        'habits': [
          for (final h in due.take(20)) {'id': h.id, 'name': h.name, 'streak': streak(h)},
        ],
      });
      if (r['ok'] != true || r['adjust'] is! Map) return null;
      answer = Map<String, dynamic>.from(r['adjust'] as Map);
      await prefs.setString(_aiKey, jsonEncode(answer));
    }
    return adjustFromJson(answer, day: _day, tasks: tasks, habits: habits);
  }

  Future<void> _apply() async {
    if (!requirePro(context, 'coach')) return;
    final offer = _offer!;
    final chosen = [
      for (final (i, c) in offer.changes.indexed)
        if (!_off.contains(i)) c,
    ];
    if (chosen.isEmpty) return;
    setState(() => _busy = true);
    final api = Api.instance;
    final done = <PlanChange>[];
    var failed = 0;
    for (final c in chosen) {
      try {
        switch (c.kind) {
          case 'move':
            await api.rescheduleTask(c.id!, focusDate: c.field == 'focus_date' ? c.toDate : null, dueDate: c.field == 'due_date' ? c.toDate : null);
          case 'rest':
            await api.setHabitLog(c.id!, c.date, 'pause');
          case 'add':
            c.savedId = await api.addTopTask(c.title, c.date);
        }
        done.add(c);
      } catch (_) {
        failed++;
      }
    }
    final prefs = await SharedPreferences.getInstance();
    if (done.isNotEmpty) await prefs.setString(_key, jsonEncode([for (final c in done) c.toJson()]));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (done.isNotEmpty) _applied = done;
    });
    toast(context, failed == 0 ? 'Done. ${_which[0].toUpperCase()}${_which.substring(1)} is lighter.' : "$failed change${failed == 1 ? '' : 's'} couldn't be made. Please try again.");
    widget.onChanged?.call();
  }

  Future<void> _undo() async {
    final list = _applied!;
    setState(() => _busy = true);
    final api = Api.instance;
    var failed = 0;
    for (final c in list) {
      try {
        switch (c.kind) {
          case 'move':
            await api.rescheduleTask(c.id!, focusDate: c.field == 'focus_date' ? c.date : null, dueDate: c.field == 'due_date' ? c.date : null);
          case 'rest':
            await api.setHabitLog(c.id!, c.date, null);
          case 'add':
            if (c.savedId != null) await api.deleteTask(c.savedId!);
        }
      } catch (_) {
        failed++;
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, 'dismissed');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _hidden = true;
    });
    toast(context, failed == 0 ? 'Undone. Your plan is back as it was.' : "Some changes couldn't be undone. Please check your tasks.");
    widget.onChanged?.call();
  }

  Future<void> _dismiss() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, 'dismissed');
    if (mounted) setState(() => _hidden = true);
  }

  String get _which => _day == _today ? 'today' : 'tomorrow';

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final p = context.pal;
    final applied = _applied;
    if (applied != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardTitle(
                '🌿 The coach lightened $_which',
                trailing: TextButton(onPressed: _busy ? null : _undo, child: const Text('Undo')),
              ),
              for (final c in applied)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('✓ ${c.doneLabel}', style: TextStyle(color: p.text, fontSize: 13)),
                ),
              const SizedBox(height: 6),
              Text('Go easy. A lighter day now is how next week goes better.', style: TextStyle(color: p.muted, fontSize: 12)),
            ],
          ),
        ),
      );
    }
    final offer = _offer!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CardTitle(
              '🌿 ${offer.headline}',
              trailing: IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Not now',
                onPressed: _dismiss,
                icon: Icon(Icons.close, size: 18, color: p.muted),
              ),
            ),
            if (offer.message.isNotEmpty) Text(offer.message, style: TextStyle(color: p.text, height: 1.4, fontSize: 13)),
            const SizedBox(height: 4),
            for (final (i, c) in offer.changes.indexed)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: !_off.contains(i),
                onChanged: (v) => setState(() => v == true ? _off.remove(i) : _off.add(i)),
                title: Text(c.label, style: TextStyle(color: p.text)),
                subtitle: c.why.isEmpty ? null : Text(c.why, style: TextStyle(color: p.muted, fontSize: 12)),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: _busy || _off.length == offer.changes.length ? null : _apply,
                  icon: Icon(Pro.pro ? Icons.check : Icons.lock_outline, size: 18),
                  label: Text(_busy ? 'Changing…' : 'Lighten $_which'),
                ),
                const SizedBox(width: 8),
                TextButton(onPressed: _dismiss, child: const Text('Not now')),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              offer.byAi ? 'Picked by the AI coach from your numbers, task titles and habit names. You can undo it.' : 'Worked out from your check-ins and habits. You can undo it.',
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
