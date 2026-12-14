import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import 'pro_screen.dart';

const freeTrackers = 2;
/// AI reads (typed or spoken) a day on the free plan; the server counts them.
const freeAiPerDay = 3;
/// Charts on the free plan go back this far; Pro adds a one-year view.
const freeChartDays = 90;

const proPitch = {
  'coach': 'The coach and life score are part of Pro.',
  'ai': 'AI help is part of Pro.',
  'aiLimit': "You've used today's $freeAiPerDay free AI reads. Pro makes them unlimited.",
  'patterns': 'Patterns are part of Pro.',
  'experiments': 'Experiments are part of Pro.',
  'report': 'The monthly report is part of Pro.',
  'trackers': 'The free plan includes $freeTrackers custom trackers. Pro gives you up to 20.',
  'wrapped': 'The rest of your Wrapped cards are part of Pro.',
  'family': 'Starting a household is part of Pro. Joining one with an invite code is free.',
  'barcode': 'The barcode scanner is part of Pro.',
  'streaks': 'Streak protection is part of Pro.',
  'charts': 'Free charts go back $freeChartDays days. Pro adds a one-year view.',
  'connections': 'Connecting Strava and Fitbit is part of Pro.',
  'challenges': 'This challenge is part of Pro. Sleep reset, Walk every day and Energising mornings are free.',
};

void openPro(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProScreen()));

/// Shown in place of a Pro feature for people on the free plan.
class ProUpsell extends StatelessWidget {
  const ProUpsell({super.key, required this.feature, this.detail});
  final String feature;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      child: Column(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.accent, p.accent2])),
          child: Icon(Icons.auto_awesome, color: p.onAccent, size: 22),
        ),
        const SizedBox(height: 12),
        Text(proPitch[feature] ?? 'This is part of Pro.', textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 15)),
        if (detail != null) ...[const SizedBox(height: 6), Text(detail!, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13))],
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: () => openPro(context), icon: const Icon(Icons.workspace_premium_outlined, size: 18), label: const Text('See Pro')),
      ]),
    );
  }
}

/// Shows [child] for Pro members, and [ProUpsell] for everyone else.
class ProGate extends StatelessWidget {
  const ProGate({super.key, required this.feature, required this.child, this.detail});
  final String feature;
  final String? detail;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Pro.state,
        builder: (context, s, _) => s.pro ? child : Padding(padding: const EdgeInsets.all(16), child: ProUpsell(feature: feature, detail: detail)),
      );
}

/// True for Pro members; otherwise explains and offers Pro, and returns false.
bool requirePro(BuildContext context, String feature) {
  if (Pro.pro) return true;
  showModalBottomSheet<void>(
    context: context,
    builder: (_) => SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: ProUpsell(feature: feature))),
  );
  return false;
}
