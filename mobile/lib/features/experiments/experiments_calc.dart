import 'dart:math' as math;

import '../../core/dates.dart';
import '../patterns/patterns.dart';
import '../patterns/patterns_data.dart';

class Experiment {
  Experiment.fromRow(Map<String, dynamic> r)
      : id = '${r['id']}',
        title = '${r['title']}',
        change = r['change'] as String?,
        metrics = [for (final m in (r['metrics'] as List?) ?? const []) '$m'],
        startDate = '${r['start_date']}',
        days = (r['days'] as num?)?.toInt() ?? 14,
        baselineDays = (r['baseline_days'] as num?)?.toInt() ?? 14,
        stoppedOn = r['stopped_on'] as String?;
  final String id, title, startDate;
  final String? change, stoppedOn;
  final List<String> metrics;
  final int days, baselineDays;

  static const columns = 'id,title,change,metrics,start_date,days,baseline_days,stopped_on,created_at';
}

const maxActiveExperiments = 3;

const experimentTemplates = [
  (title: 'No caffeine after noon', change: 'No coffee, tea or energy drinks after 12pm', days: 14, metrics: ['sleep', 'sleep_quality', 'energy']),
  (title: 'No phone in bed', change: "Phone stays out of reach once I'm in bed", days: 14, metrics: ['sleep', 'sleep_quality', 'mood']),
  (title: 'Lights out by 11pm', change: 'In bed with the lights off by 11pm', days: 14, metrics: ['sleep', 'energy', 'mood']),
  (title: 'Walk 8,000 steps a day', change: '8,000+ steps every day', days: 14, metrics: ['mood', 'energy', 'sleep']),
  (title: '10 minutes of meditation', change: '10 minutes of quiet breathing or meditation', days: 14, metrics: ['stress', 'mood']),
  (title: 'No food delivery', change: 'Cook or eat out in person; no delivery apps', days: 21, metrics: ['spend', 'mood']),
];

typedef ExperimentDates = ({String start, String end, String plannedEnd, String baseStart, String baseEnd});

ExperimentDates experimentDates(Experiment e) {
  final plannedEnd = addDays(e.startDate, e.days - 1);
  final end = e.stoppedOn != null && e.stoppedOn!.compareTo(plannedEnd) < 0 ? e.stoppedOn! : plannedEnd;
  return (start: e.startDate, end: end, plannedEnd: plannedEnd, baseStart: addDays(e.startDate, -e.baselineDays), baseEnd: addDays(e.startDate, -1));
}

/// upcoming, running, finished or stopped.
String experimentState(Experiment e, String today) {
  final d = experimentDates(e);
  if (e.stoppedOn != null && e.stoppedOn!.compareTo(d.plannedEnd) < 0) return 'stopped';
  if (today.compareTo(d.start) < 0) return 'upcoming';
  return today.compareTo(d.end) > 0 ? 'finished' : 'running';
}

bool isLive(Experiment e, String today) => const ['running', 'upcoming'].contains(experimentState(e, today));

int dayNumber(Experiment e, String today) => math.min(e.days, math.max(0, today.compareTo(e.startDate) < 0 ? 0 : dateRange(e.startDate, today).length));

class MetricResult {
  MetricResult(this.metric, this.verdict, this.text, this.detail);
  final String metric, verdict, text, detail; // better worse same early
}

class ExperimentResult {
  ExperimentResult(this.state, this.day, this.kept, this.missed, this.unlogged, this.results);
  final String state;
  final int day, kept, missed, unlogged;
  final List<MetricResult> results;
}

String _confidence(double p) => p < 0.01 ? 'Very likely a real change' : p < 0.05 ? 'Likely a real change' : 'Possibly a real change';

/// Days you kept to the change compared with the days just before it started.
/// Days you missed are left out, so they don't water down the effect.
ExperimentResult experimentResult(Experiment e, Map<String, bool> logs, DayRows rows, String today, String Function(num) money) {
  final state = experimentState(e, today);
  final d = experimentDates(e);
  final last = d.end.compareTo(today) < 0 ? d.end : today;
  final during = last.compareTo(d.start) >= 0 ? dateRange(d.start, last) : <String>[];
  final keptDays = during.where((x) => logs[x] == true).toList();
  final missed = during.where((x) => logs[x] == false).length;
  final before = dateRange(d.baseStart, d.baseEnd);
  final done = state == 'finished' || state == 'stopped';
  final results = <MetricResult>[];
  for (final metric in e.metrics.where((m) => metrics.any((x) => x.id == m))) {
    final a = [for (final x in keptDays) outcome(rows, metric, x)].whereType<num>().toList();
    final b = [for (final x in before) outcome(rows, metric, x)].whereType<num>().toList();
    final c = compareGroups(a, b);
    final info = metricInfo(metric);
    if (c == null) {
      results.add(MetricResult(metric, 'early', '${info.label}: not enough data yet',
          'Needs 5+ days with ${info.label.toLowerCase()} logged on each side. So far: ${a.length} during, ${b.length} before.'));
      continue;
    }
    final raw = describePattern(metric, info.night ? 'on nights during the experiment' : 'during the experiment', c, money);
    final text = raw.replaceFirst(' (', raw.contains('about the same') ? ' as before (' : ' than before (');
    final real = c.p < 0.1 && c.diff.abs() >= minDiff(metric, [...a, ...b]);
    final base = '${c.nA} ${c.nA == 1 ? 'day' : 'days'} during, ${c.nB} before.';
    if (!real) {
      results.add(MetricResult(metric, 'same', text, '${done ? 'No clear change' : 'No clear change yet'}; the difference is small or could be chance. $base'));
    } else {
      final better = (c.diff > 0) == (info.better == 'up');
      results.add(MetricResult(metric, better ? 'better' : 'worse', text, '${_confidence(c.p)}. $base'));
    }
  }
  return ExperimentResult(state, dayNumber(e, last), keptDays.length, missed, during.length - keptDays.length - missed, results);
}
