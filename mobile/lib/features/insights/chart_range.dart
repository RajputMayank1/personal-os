import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/server.dart';
import '../pro/pro_gate.dart';

/// 7, 30 and 90 days are free. The one-year view is Pro, and draws weekly
/// averages, since a year of days is too many bars.
const yearRange = 365;

/// The range to show: a one-year pick falls back to 90 days if Pro has lapsed.
int shownRange(int picked) => picked > freeChartDays && !Pro.pro ? freeChartDays : picked;

class ChartRangePicker extends StatelessWidget {
  const ChartRangePicker({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Pro.state,
        builder: (context, s, _) => SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: 7, label: Text('7 days')),
            const ButtonSegment(value: 30, label: Text('30 days')),
            const ButtonSegment(value: 90, label: Text('90 days')),
            ButtonSegment(value: yearRange, label: const Text('1 year'), icon: s.pro ? null : const Icon(Icons.lock_outline, size: 14)),
          ],
          selected: {shownRange(value)},
          onSelectionChanged: (sel) {
            final n = sel.first;
            if (n > freeChartDays && !requirePro(context, 'charts')) return;
            onChanged(n);
          },
        ),
      );
}

/// Daily values folded into weeks, counted back from the last day: each
/// week is the average of its days that have a value.
List<num?> weekly(List<num?> daily) {
  final out = <num?>[];
  for (var end = daily.length; end > 0; end -= 7) {
    final week = daily.sublist(math.max(0, end - 7), end).whereType<num>().toList();
    out.insert(0, week.isEmpty ? null : week.reduce((a, b) => a + b) / week.length);
  }
  return out;
}

/// Labels for [weekly]: each week's first day, as day/month.
List<String> weekLabels(List<String> dates) {
  final out = <String>[];
  for (var end = dates.length; end > 0; end -= 7) {
    final d = parseIso(dates[math.max(0, end - 7)]);
    out.insert(0, '${d.day}/${d.month}');
  }
  return out;
}
