import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../patterns/patterns.dart' show strengthLabel;
import '../patterns/patterns_data.dart';
import 'cross_life.dart';

/// "😴 Sleep → 💸 Money"
class _Areas extends StatelessWidget {
  const _Areas(this.link);
  final LifeLink link;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final a = lifeAreas[link.from]!, b = lifeAreas[link.to]!;
    Widget pill(({String emoji, String label}) x) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: p.surface2.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(20)),
          child: Text('${x.emoji} ${x.label}', style: TextStyle(color: p.text, fontSize: 11, fontWeight: FontWeight.w600)),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      pill(a),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Icon(Icons.arrow_forward, size: 13, color: p.muted)),
      pill(b),
    ]);
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow(this.link);
  final LifeLink link;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = link.good ? p.good : const Color(0xFFF97316);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Areas(link),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            margin: const EdgeInsets.only(top: 5),
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(link.text, style: TextStyle(color: p.text, fontSize: 14, height: 1.3)),
              const SizedBox(height: 2),
              Text('${strengthLabel[link.strength]} · ${link.nA} days with, ${link.nB} without', style: TextStyle(color: p.muted, fontSize: 11)),
            ]),
          ),
        ]),
      ]),
    );
  }
}

/// Links between parts of your life (sleep and money, workouts and mood…), on the Insights tab.
class LifeLinksCard extends StatefulWidget {
  const LifeLinksCard({super.key, required this.data});
  final LifeLinks? data;
  @override
  State<LifeLinksCard> createState() => _LifeLinksCardState();
}

class _LifeLinksCardState extends State<LifeLinksCard> {
  bool _hints = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = widget.data;
    final sure = d?.links.where((l) => l.sure).toList() ?? const <LifeLink>[];
    final hints = d?.links.where((l) => !l.sure).take(6).toList() ?? const <LifeLink>[];
    final shown = Pro.pro ? sure.take(8).toList() : sure.take(1).toList();
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('Across your life'),
        Text('How sleep, mood, money, habits and workouts affect each other.', style: TextStyle(color: p.muted, fontSize: 12)),
        const SizedBox(height: 6),
        if (d == null)
          Text("Couldn't work these out right now. Pull down to try again.", style: TextStyle(color: p.muted, fontSize: 13))
        else if (!d.enoughDays)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Links show up after about two weeks of check-ins. You have ${d.checkins} of $patternMinDays so far. The 10-second check-in on Today is the quickest way there.',
                style: TextStyle(color: p.muted, fontSize: 13)),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: d.checkins / patternMinDays, minHeight: 6, backgroundColor: p.border, color: p.accent),
            ),
          ])
        else if (sure.isEmpty)
          Text('No clear links yet. They get easier to spot the more days you log mood, sleep and spending.', style: TextStyle(color: p.muted, fontSize: 13))
        else ...[
          for (final l in shown) _LinkRow(l),
          if (!Pro.pro && sure.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${sure.length - 1} more ${sure.length == 2 ? 'link' : 'links'} with Pro.', style: TextStyle(color: p.accent, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
        ],
        if (Pro.pro && d != null && d.enoughDays && hints.isNotEmpty) ...[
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
          if (_hints) for (final l in hints) _LinkRow(l),
        ],
        const SizedBox(height: 8),
        Text('Worked out on your phone from your last $patternDays days. Two things moving together doesn\'t prove one causes the other.', style: TextStyle(color: p.muted, fontSize: 11)),
      ]),
    );
  }
}

/// The surest link, on Today. Shows nothing until there is one.
class LifeLinkToday extends StatelessWidget {
  const LifeLinkToday({super.key, required this.link, this.onTap});
  final LifeLink? link;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = link;
    if (l == null) return const SizedBox.shrink();
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: HeroGlassCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('ACROSS YOUR LIFE', style: AppType.kicker(p.faint))),
            _Areas(l),
          ]),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Text(l.text, style: AppType.serif(size: 19, color: p.text))),
            Icon(Icons.chevron_right, color: p.muted),
          ]),
        ]),
      ),
    );
  }
}
