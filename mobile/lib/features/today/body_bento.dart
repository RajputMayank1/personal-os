import 'package:flutter/material.dart';

import '../../core/dusk.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';

/// Sleep and water on Today, in the Dusk style: a glowing sleep gauge with
/// dot-matrix hours, and a glass that fills as you drink.
class BodyBento extends StatefulWidget {
  const BodyBento({super.key, required this.today, required this.onWater, required this.onSleep, this.onCoach, this.extra});
  final DailyEntry? today;
  final Future<void> Function(int ml) onWater;
  final VoidCallback onSleep;
  final VoidCallback? onCoach;

  /// Shown under the water card (the workout strip).
  final Widget? extra;

  @override
  State<BodyBento> createState() => _BodyBentoState();
}

class _BodyBentoState extends State<BodyBento> {
  Goals _goals = const Goals();

  @override
  void initState() {
    super.initState();
    Api.instance.goals().then((g) {
      if (mounted) setState(() => _goals = g);
    }).catchError((_) {});
  }

  /// "45 min", "1 h", "1 h 20 min".
  static String _span(int min) => min < 60 ? '$min min' : min % 60 == 0 ? '${min ~/ 60} h' : '${min ~/ 60} h ${min % 60} min';

  static String _hm(int min) => '${min ~/ 60}:${(min % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final sleep = _SleepCard(minutes: widget.today?.sleepMin, goal: _goals.sleepMin, onTap: widget.onSleep, onCoach: widget.onCoach);
    final water = _WaterCard(ml: widget.today?.waterMl ?? 0, goal: _goals.waterMl, onWater: widget.onWater, onCoach: widget.onCoach, extra: widget.extra);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 640
          ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: sleep), const SizedBox(width: 12), Expanded(child: water)]))
          : Column(children: [sleep, const SizedBox(height: 12), water]),
    );
  }
}

class _SleepCard extends StatelessWidget {
  const _SleepCard({required this.minutes, required this.goal, required this.onTap, this.onCoach});
  final int? minutes;
  final int goal;
  final VoidCallback onTap;
  final VoidCallback? onCoach;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = minutes;
    final f = m == null || goal <= 0 ? 0.0 : m / goal;
    return GlassCard(
      radius: 24,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('🌙', style: TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Text('Sleep', style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 15)),
          const Spacer(),
          if (onCoach != null) CoachChip('AI sleep coach', onTap: onCoach),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          StatusChip(f),
          const SizedBox(width: 8),
          Flexible(child: Text('Goal ${_BodyBentoState._hm(goal)} h', style: TextStyle(color: p.muted, fontSize: 12))),
        ]),
        const SizedBox(height: 6),
        Center(
          child: SleepGauge(
            fraction: f,
            size: 170,
            child: m == null
                ? Text('Log last night', style: TextStyle(color: p.muted, fontSize: 13, fontWeight: FontWeight.w600))
                : Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    DotDigits(_BodyBentoState._hm(m), height: 30, color: p.accent),
                    const SizedBox(width: 4),
                    Text('h', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
                  ]),
          ),
        ),
        Row(children: [
          Expanded(
            child: Text(
              m == null ? 'Add your bedtime and wake time in the check-in.' : m >= goal ? 'You hit your sleep goal.' : '${_BodyBentoState._span(goal - m)} short of your goal.',
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
          ),
          Text('Exact times', style: TextStyle(color: p.text, fontSize: 12, fontWeight: FontWeight.w600, decoration: TextDecoration.underline, decorationColor: p.muted)),
        ]),
      ]),
    );
  }
}

class _WaterCard extends StatefulWidget {
  const _WaterCard({required this.ml, required this.goal, required this.onWater, this.onCoach, this.extra});
  final int ml;
  final int goal;
  final Future<void> Function(int ml) onWater;
  final VoidCallback? onCoach;
  final Widget? extra;

  @override
  State<_WaterCard> createState() => _WaterCardState();
}

class _WaterCardState extends State<_WaterCard> {
  /// What the last tap added, so Undo takes back exactly that.
  final _added = <int>[];

  Future<void> _add(int ml) async {
    await widget.onWater(ml);
    if (ml > 0) {
      _added.add(ml);
    } else if (_added.isNotEmpty) {
      _added.removeLast();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ml = widget.ml, goal = widget.goal;
    final f = goal <= 0 ? 0.0 : ml / goal;
    final glasses = (ml / 250).floor();
    final goalGlasses = (goal / 250).ceil();
    String litres(int v) => (v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : (v % 100 == 0 ? 1 : 2));
    return GlassCard(
      radius: 24,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('💧', style: TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Text('Water', style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 15)),
          const Spacer(),
          if (widget.onCoach != null) CoachChip('AI coach', onTap: widget.onCoach),
        ]),
        const SizedBox(height: 8),
        StatusChip(f),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          WaterGlass(fraction: f, width: 70),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                DotDigits('$glasses', height: 34, color: p.accent2),
                const SizedBox(width: 8),
                Flexible(child: Text('of $goalGlasses glasses', style: TextStyle(color: p.muted, fontSize: 13))),
              ]),
              const SizedBox(height: 2),
              Text('${litres(ml)} of ${litres(goal)} L', style: TextStyle(color: p.muted, fontSize: 12, fontFeatures: AppType.tabular)),
              const SizedBox(height: 10),
              PillProgress(value: f, segments: goalGlasses, height: 12),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Glass 250 ml'), onPressed: () => _add(250)),
          ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Bottle 0.5 L'), onPressed: () => _add(500)),
          if (ml > 0) ActionChip(avatar: const Icon(Icons.undo_rounded, size: 16), label: const Text('Undo'), onPressed: () => _add(-(_added.isNotEmpty ? _added.last : 250))),
        ]),
        ?widget.extra,
      ]),
    );
  }
}
