import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../experiments/experiments_screen.dart';
import '../pro/pro_gate.dart';
import 'patterns.dart';
import 'patterns_data.dart';

/// Plain-language patterns across everything you track, with how sure we are.
class PatternsCard extends StatefulWidget {
  const PatternsCard({super.key, required this.data});
  final PatternContext? data;
  @override
  State<PatternsCard> createState() => _PatternsCardState();
}

class _PatternsCardState extends State<PatternsCard> {
  bool _hints = false;

  void _experiments([Finding? f]) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ExperimentsScreen(suggestion: f?.test),
      ));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (!Pro.pro) return const ProUpsell(feature: 'patterns', detail: 'See what really goes with your better days: sleep, habits, workouts, drinks, spending and your own trackers.');
    final d = widget.data;
    final findings = d?.findings ?? const <Finding>[];
    final sure = findings.where((f) => f.strength != 'hint').take(6).toList();
    final hints = findings.where((f) => f.strength == 'hint').take(6).toList();
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(
          'Patterns',
          trailing: TextButton.icon(onPressed: _experiments, icon: const Icon(Icons.science_outlined, size: 16), label: const Text('Experiments')),
        ),
        if (d == null)
          Text("Couldn't work out patterns right now. Pull down to try again.", style: TextStyle(color: p.muted, fontSize: 13))
        else if (d.checkins < patternMinDays)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Patterns show up after about two weeks of check-ins. You have ${d.checkins} of $patternMinDays so far in the last $patternDays days.',
                style: TextStyle(color: p.muted, fontSize: 13)),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: d.checkins / patternMinDays, minHeight: 6, backgroundColor: p.border, color: p.accent),
            ),
          ])
        else if (sure.isEmpty)
          Text("No clear patterns yet. That's normal early on; they get easier to spot the more days you log.", style: TextStyle(color: p.muted, fontSize: 13))
        else
          for (final f in sure) _Row(f: f, onTest: f.test == null ? null : () => _experiments(f)),
        if (hints.isNotEmpty) ...[
          InkWell(
            onTap: () => setState(() => _hints = !_hints),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Text('Early hints (${hints.length})', style: TextStyle(color: p.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                Icon(_hints ? Icons.expand_less : Icons.expand_more, color: p.muted, size: 18),
              ]),
            ),
          ),
          if (_hints) for (final f in hints) _Row(f: f, onTest: f.test == null ? null : () => _experiments(f)),
        ],
        const SizedBox(height: 8),
        Text(
          'From your last $patternDays days. A pattern means two things tend to move together, not that one causes the other; an experiment is the way to find out. Add anything you want checked as a tracker or a habit, and it will be compared here.',
          style: TextStyle(color: p.muted, fontSize: 11),
        ),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.f, this.onTest});
  final Finding f;
  final VoidCallback? onTest;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = f.good ? p.good : const Color(0xFFF97316);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          margin: const EdgeInsets.only(top: 5),
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle, boxShadow: [BoxShadow(color: c.withValues(alpha: 0.5), blurRadius: 6)]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.text, style: TextStyle(color: p.text, fontSize: 14, height: 1.3)),
            const SizedBox(height: 3),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${strengthLabel[f.strength]} · ${f.nA} days with, ${f.nB} without', style: TextStyle(color: p.muted, fontSize: 11)),
              if (onTest != null)
                GestureDetector(onTap: onTest, child: Text('  ·  Test it', style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w600))),
            ]),
          ]),
        ),
      ]),
    );
  }
}
