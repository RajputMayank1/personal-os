import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/charts.dart';
import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';

/// Activities with their emoji, gradient and offered countdowns, as on the
/// website (src/lib/calc/timelog.ts).
class Activity {
  const Activity(this.label, this.emoji, this.ring, this.lengths);
  final String label, emoji;
  final List<String> ring;
  final List<int> lengths;
  List<Color> get colors => ring.map(hex).toList();
}

const activities = [
  Activity('Meditation', '🧘', ['#a78bfa', '#6366f1'], [5, 10, 15, 20, 30]),
  Activity('Reading', '📖', ['#fcd34d', '#f97316'], [15, 30, 45, 60]),
  Activity('Exercise', '🏃', ['#a3e635', '#10b981'], [15, 30, 45, 60]),
  Activity('Study', '📚', ['#38bdf8', '#2563eb'], [25, 50, 90]),
  Activity('Yoga', '🤸', ['#5eead4', '#0891b2'], [10, 20, 30, 45]),
  Activity('Prayer', '🙏', ['#fde047', '#f59e0b'], [5, 10, 15, 30]),
  Activity('Breathing', '🌬️', ['#67e8f9', '#0ea5e9'], [3, 5, 10]),
  Activity('Walk', '🚶', ['#86efac', '#14b8a6'], [15, 30, 45]),
  Activity('Journaling', '✍️', ['#fda4af', '#ec4899'], [5, 10, 15]),
  Activity('Music practice', '🎵', ['#e879f9', '#9333ea'], [15, 30, 60]),
];

bool _same(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

Activity activityOf(String label) => activities.where((a) => _same(a.label, label)).firstOrNull ?? Activity(label.trim(), '⏱️', const ['#d4d4d8', '#71717a'], const [15, 30, 60]);

/// Days in a row with the activity (at least [goal] minutes, or any time with no goal). An open today doesn't break it.
int activityStreak(Map<String, num> byDay, String today, [num goal = 0]) {
  bool hit(String d) => (byDay[d] ?? 0) >= (goal < 1 ? 1 : goal);
  var d = hit(today) ? today : addDays(today, -1);
  var n = 0;
  while (hit(d) && n < 3650) {
    n++;
    d = addDays(d, -1);
  }
  return n;
}

String formatMins(num m) {
  final v = m.round();
  if (v < 60) return '${v}m';
  final h = v ~/ 60, r = v % 60;
  return r == 0 ? '${h}h' : '${h}h ${r}m';
}

/// Time log: meditation, reading, practice… time for what matters.
class TimeLogScreen extends StatefulWidget {
  const TimeLogScreen({super.key});
  @override
  State<TimeLogScreen> createState() => _TimeLogScreenState();
}

class _Tracked {
  _Tracked(this.label, this.a, this.goal, this.today, this.week, this.streak, this.by);
  final String label;
  final Activity a;
  final num goal, today, week;
  final int streak;
  final Map<String, num> by;
}

class _TimeLogScreenState extends State<TimeLogScreen> with Loader {
  static const weeks = 26;
  List<TimeEntry> _entries = [];
  TimeEntry? _running;
  Map<String, num> _goals = {};
  String? _selected;
  String _label = 'Meditation';
  int? _length = 10;
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Future<void> fetch() async {
    final since = AppClock.now().subtract(const Duration(days: weeks * 7));
    final r = await Future.wait([Api.instance.timeEntries(since), Api.instance.runningTimer(), Rows.instance.list('time_goals')]);
    _entries = (r[0] as List<TimeEntry>).where((e) => e.endedAt != null).toList();
    _running = r[1] as TimeEntry?;
    _goals = {for (final g in r[2] as List<Map<String, dynamic>>) '${g['label']}': asNum(g['daily_min'])};
    _tick?.cancel();
    if (_running != null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        final run = _running;
        if (!mounted || run == null) return;
        if (run.plannedMin != null && AppClock.now().difference(run.startedAt).inSeconds >= run.plannedMin! * 60) {
          _stop(finished: true);
        } else {
          setState(() {});
        }
      });
    }
  }

  List<String> get _labels {
    final out = activities.map((a) => a.label).toList();
    for (final e in _entries) {
      if (e.label.trim().isNotEmpty && !out.any((o) => _same(o, e.label))) out.add(e.label.trim());
    }
    return out;
  }

  List<_Tracked> _tracked(String today) {
    final week = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
    final list = <_Tracked>[];
    for (final label in _labels) {
      final by = <String, num>{};
      for (final e in _entries.where((e) => _same(e.label, label))) {
        final d = isoDate(e.startedAt);
        by[d] = (by[d] ?? 0) + e.minutes;
      }
      final goal = _goals.entries.where((g) => _same(g.key, label)).firstOrNull?.value ?? 0;
      final weekMin = week.fold<num>(0, (s, d) => s + (by[d] ?? 0));
      if (goal == 0 && weekMin == 0 && by.isEmpty) continue;
      list.add(_Tracked(label, activityOf(label), goal, (by[today] ?? 0).round(), weekMin.round(), activityStreak(by, today, goal), by));
    }
    list.sort((a, b) => b.week != a.week ? b.week.compareTo(a.week) : b.goal.compareTo(a.goal));
    return list;
  }

  Future<void> _start() async {
    HapticFeedback.mediumImpact();
    if (await attempt(context, () => Api.instance.startTimer(label: _label, deep: false, plannedMin: _length))) reload();
  }

  Future<void> _stop({bool finished = false}) async {
    final r = _running;
    if (r == null) return;
    _tick?.cancel();
    setState(() => _running = null);
    if (finished) HapticFeedback.heavyImpact();
    if (await attempt(context, () => Api.instance.stopTimer(r.id), done: finished ? '${activityOf(r.label).emoji} ${r.plannedMin} min of ${r.label} done' : 'Saved ${formatMins(r.minutes)} of ${r.label}')) reload();
  }

  Future<void> _manual() async {
    final v = await showFormSheet(context, title: 'Log time you already spent', fields: [
      FormFieldSpec('label', 'Activity', kind: FieldKind.choice, required: true, options: {for (final l in _labels.take(14)) l: '${activityOf(l).emoji} $l'}),
      const FormFieldSpec('minutes', 'Minutes', kind: FieldKind.number, required: true, decimals: false, min: 1, max: 960),
      const FormFieldSpec('date', 'Day', kind: FieldKind.date, required: true),
      const FormFieldSpec('time', 'Started at', kind: FieldKind.time),
    ], initial: {'label': _label, 'date': todayIso(), 'time': '07:00'});
    if (v == null || !mounted) return;
    final t = '${v['time'] ?? '07:00'}';
    final d = parseIso(v['date'] as String);
    final start = DateTime(d.year, d.month, d.day, int.parse(t.substring(0, 2)), int.parse(t.substring(3, 5)));
    final startUtc = AppClock.instant(start);
    final end = startUtc.add(Duration(minutes: (v['minutes'] as num).round()));
    if (await attempt(context, () => Rows.instance.insert('time_entries', {'label': v['label'], 'deep': false, 'started_at': startUtc.toIso8601String(), 'ended_at': end.toIso8601String()}), done: 'Logged')) reload();
  }

  Future<void> _goal() async {
    final v = await showFormSheet(context, title: 'Daily goal', saveLabel: 'Save goal', fields: [
      FormFieldSpec('label', 'Activity', kind: FieldKind.choice, required: true, options: {for (final l in _labels.take(14)) l: '${activityOf(l).emoji} $l'}),
      const FormFieldSpec('minutes', 'Minutes a day', kind: FieldKind.number, decimals: false, min: 0, max: 960, hint: 'Leave empty to remove the goal'),
    ], initial: {'label': _selected ?? _label});
    if (v == null || !mounted) return;
    final label = v['label'] as String;
    final m = (v['minutes'] as num?)?.round() ?? 0;
    final ok = await attempt(context, () async {
      final existing = _goals.keys.where((k) => _same(k, label)).firstOrNull;
      if (m == 0) {
        if (existing != null) await Rows.instance.delete('time_goals', {'label': existing});
      } else if (existing != null) {
        await Rows.instance.update('time_goals', {'label': existing}, {'daily_min': m});
      } else {
        await Rows.instance.insert('time_goals', {'label': label, 'daily_min': m});
      }
    }, done: m > 0 ? 'Goal: $m min of $label a day' : 'Goal for $label removed');
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final tracked = loading ? <_Tracked>[] : _tracked(today);
    final todayTotal = tracked.fold<num>(0, (s, t) => s + t.today);
    final weekTotal = tracked.fold<num>(0, (s, t) => s + t.week);
    final best = tracked.isEmpty ? null : (tracked.toList()..sort((a, b) => b.streak.compareTo(a.streak))).first;
    final selected = tracked.where((t) => _same(t.label, _selected ?? '')).firstOrNull ?? tracked.firstOrNull;
    final maxWeek = tracked.fold<num>(1, (m, t) => t.week > m ? t.week : m);
    final recent = _entries.where((e) => isoDate(e.startedAt).compareTo(addDays(today, -13)) >= 0).take(30).toList();
    final week = [for (var i = 6; i >= 0; i--) addDays(today, -i)];

    return AreaPage(
      title: 'Time log',
      actions: [IconButton(tooltip: 'Log time you already spent', onPressed: _manual, icon: const Icon(Icons.more_time))],
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 48), children: [
                Text('Meditation, reading, practice: time for what matters', style: TextStyle(color: p.muted)),
                const SizedBox(height: 12),
                _timerCard(context),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: GlassCard(child: Stat(label: 'Today', value: formatMins(todayTotal)))),
                  const SizedBox(width: 8),
                  Expanded(child: GlassCard(child: Stat(label: 'This week', value: formatMins(weekTotal)))),
                  const SizedBox(width: 8),
                  Expanded(child: GlassCard(child: Stat(label: 'Best streak', value: (best?.streak ?? 0) > 0 ? '🔥 ${best!.streak}d' : '—'))),
                ]),
                if (tracked.any((t) => t.goal > 0)) ...[
                  const SizedBox(height: 12),
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const CardTitle('Today’s goals'),
                      Wrap(spacing: 16, runSpacing: 12, children: [
                        for (final t in tracked.where((t) => t.goal > 0))
                          GestureDetector(
                            onTap: () => setState(() => _selected = t.label),
                            child: Column(children: [
                              Ring(
                                value: t.today / t.goal,
                                colors: t.a.colors,
                                size: 88,
                                child: Column(mainAxisSize: MainAxisSize.min, children: [
                                  Text(t.a.emoji, style: const TextStyle(fontSize: 20)),
                                  Text(t.today >= t.goal ? 'Done' : '${t.today}/${t.goal.round()}m', style: TextStyle(color: p.text, fontSize: 11, fontWeight: FontWeight.w700)),
                                ]),
                              ),
                              const SizedBox(height: 4),
                              Text(t.label, style: TextStyle(color: p.text, fontSize: 12, fontWeight: FontWeight.w600)),
                              if (t.streak > 0) Text('🔥 ${t.streak} day${t.streak == 1 ? '' : 's'}', style: TextStyle(color: p.muted, fontSize: 11)),
                            ]),
                          ),
                      ]),
                    ]),
                  ),
                ],
                if (tracked.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const CardTitle('This week by activity'),
                      if (weekTotal == 0) Text('Nothing logged in the last 7 days.', style: TextStyle(color: p.muted)),
                      for (final t in tracked.where((t) => t.week > 0))
                        InkWell(
                          onTap: () => setState(() => _selected = t.label),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Text('${t.a.emoji} ${t.label}', style: TextStyle(color: p.text)),
                                if (t.streak > 1) Text('  🔥 ${t.streak}', style: TextStyle(color: p.muted, fontSize: 12)),
                                const Spacer(),
                                Text(formatMins(t.week), style: TextStyle(color: p.muted)),
                              ]),
                              const SizedBox(height: 4),
                              LayoutBuilder(
                                builder: (context, c) => Stack(children: [
                                  Container(height: 10, decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(6))),
                                  Container(
                                    height: 10,
                                    width: c.maxWidth * (t.week / maxWeek).clamp(0.03, 1),
                                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), gradient: LinearGradient(colors: t.a.colors)),
                                  ),
                                ]),
                              ),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                ],
                if (selected != null) ...[
                  const SizedBox(height: 12),
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CardTitle('${selected.a.emoji} ${selected.label}, last 6 months'),
                      if (tracked.length > 1)
                        SizedBox(
                          height: 36,
                          child: ListView(scrollDirection: Axis.horizontal, children: [
                            for (final t in tracked)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(label: Text('${t.a.emoji} ${t.label}'), selected: t.label == selected.label, onSelected: (_) => setState(() => _selected = t.label)),
                              ),
                          ]),
                        ),
                      const SizedBox(height: 10),
                      WeekColumns(days: [for (final d in week) (d, (selected.by[d] ?? 0).round())], goal: selected.goal, colors: selected.a.colors),
                      const SizedBox(height: 14),
                      Heatmap(
                        values: {for (final e in selected.by.entries) e.key: (e.value / (selected.goal > 0 ? selected.goal : 30)).clamp(0, 1).toDouble()},
                        end: today,
                        weeks: weeks,
                        color: selected.a.colors.last,
                      ),
                    ]),
                  ),
                ],
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CardTitle('Recent', trailing: TextButton.icon(onPressed: _manual, icon: const Icon(Icons.add, size: 16), label: const Text('Log time'))),
                    if (recent.isEmpty) Text('Sessions you finish show here.', style: TextStyle(color: p.muted)),
                    for (final e in recent)
                      Dismissible(
                        key: ValueKey(e.id),
                        direction: DismissDirection.endToStart,
                        background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: Icon(Icons.delete_outline, color: p.bad)),
                        onDismissed: (_) async {
                          if (await attempt(context, () => Rows.instance.delete('time_entries', {'id': e.id}), done: 'Deleted')) reload();
                        },
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Text(activityOf(e.label).emoji, style: const TextStyle(fontSize: 20)),
                          title: Text(e.label, style: TextStyle(color: p.text)),
                          subtitle: Text('${weekdayShort[weekdayBit(isoDate(e.startedAt))]} ${e.startedAt.day} ${monthNames[e.startedAt.month - 1].substring(0, 3)} · ${e.startedAt.hour.toString().padLeft(2, '0')}:${e.startedAt.minute.toString().padLeft(2, '0')}', style: TextStyle(color: p.muted, fontSize: 12)),
                          trailing: Text(formatMins(e.minutes), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  onTap: _goal,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CardTitle('Daily goals', trailing: Text('Set', style: TextStyle(color: p.accent, fontWeight: FontWeight.w600))),
                    if (_goals.isEmpty) Text('No goals yet.', style: TextStyle(color: p.muted)),
                    for (final g in _goals.entries) Text('${activityOf(g.key).emoji} ${g.key}: ${g.value.round()} min a day', style: TextStyle(color: p.text)),
                    const SizedBox(height: 6),
                    Text('A streak counts days you reach the goal (or any time, with no goal).', style: TextStyle(color: p.muted, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
    );
  }

  Widget _timerCard(BuildContext context) {
    final p = context.pal;
    final r = _running;
    if (r != null) {
      final a = activityOf(r.label);
      final secs = AppClock.now().difference(r.startedAt).inSeconds;
      final planned = r.plannedMin == null ? null : r.plannedMin! * 60;
      final shown = planned == null ? secs : (planned - secs).clamp(0, planned);
      final mm = (shown ~/ 60).toString().padLeft(2, '0'), ss = (shown % 60).toString().padLeft(2, '0');
      return GlassCard(
        child: Column(children: [
          Ring(
            value: planned == null ? (secs % 3600) / 3600 : secs / planned,
            colors: a.colors,
            size: 180,
            stroke: 12,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(a.emoji, style: const TextStyle(fontSize: 28)),
              Text('$mm:$ss', style: TextStyle(color: p.text, fontSize: 34, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
              Text(planned == null ? r.label : 'left of ${r.plannedMin} min', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_rounded), label: Text(r.deep ? 'Stop focus session' : 'Stop and save')),
        ]),
      );
    }
    final a = activityOf(_label);
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('Start a session'),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final l in _labels.take(12))
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('${activityOf(l).emoji} $l'),
                  selected: _same(l, _label),
                  onSelected: (_) => setState(() {
                    _label = l;
                    final lens = activityOf(l).lengths;
                    _length = lens.contains(_length) ? _length : lens.first;
                  }),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 6, children: [
          for (final m in a.lengths) ChoiceChip(label: Text('$m min'), selected: _length == m, onSelected: (_) => setState(() => _length = m)),
          ChoiceChip(label: const Text('Stopwatch'), selected: _length == null, onSelected: (_) => setState(() => _length = null)),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(onPressed: _start, icon: const Icon(Icons.play_arrow_rounded), label: Text('Start ${a.label.toLowerCase()}${_length != null ? ' · $_length min' : ''}')),
        ),
      ]),
    );
  }
}
