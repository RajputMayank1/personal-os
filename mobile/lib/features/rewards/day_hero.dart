import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import 'lantern_screen.dart';
import 'rewards_calc.dart';
import 'rewards_screen.dart';
import 'rewards_store.dart';

/// The top of Today: life score, level and XP, today's goals and the
/// Lantern Lift button that unlocks when they're all done.
class DayHero extends StatelessWidget {
  const DayHero({super.key, this.lifeScore, this.lifeDiff, this.onScore, this.onChanged});
  final int? lifeScore;
  final int? lifeDiff;
  final VoidCallback? onScore;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: RewardsStore.instance,
        builder: (context, _) {
          final s = RewardsStore.instance.last;
          final p = context.pal;
          final level = s?.level ?? LevelInfo(RewardsStore.instance.xp);
          return GlassCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const RewardsScreen()));
              onChanged?.call();
            },
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                GestureDetector(onTap: onScore, child: ScoreRing(score: lifeScore, size: 74)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('Level ${level.level}', style: TextStyle(color: p.text, fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: -0.3)),
                      const SizedBox(width: 6),
                      Flexible(child: Text(level.title, overflow: TextOverflow.ellipsis, style: AppType.scriptHeading(22, p.accent2))),
                    ]),
                    const SizedBox(height: 6),
                    XpBar(level.progress),
                    const SizedBox(height: 5),
                    Text(
                      [
                        '${level.toNext} XP to level ${level.level + 1}',
                        if ((s?.todayXp ?? 0) > 0) '+${s!.todayXp} today',
                      ].join(' · '),
                      style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                    if (lifeScore != null && lifeDiff != null && lifeDiff != 0)
                      Text('Life score ${lifeDiff! > 0 ? '↑' : '↓'} ${lifeDiff!.abs()} on last week', style: TextStyle(color: lifeDiff! > 0 ? p.good : p.warn, fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]),
              if (s != null) ...[
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: Wrap(spacing: 6, runSpacing: 6, children: [for (final g in s.goals) GoalChip(g)])),
                  const SizedBox(width: 8),
                  _GameButton(unlocked: s.complete, left: s.goals.length - s.goalsDone, onPlayed: onChanged),
                ]),
              ],
            ]),
          );
        },
      );
}

class GoalChip extends StatelessWidget {
  const GoalChip(this.g, {super.key});
  final DayGoal g;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: g.done ? p.good.withValues(alpha: 0.14) : p.surface2.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: g.done ? p.good.withValues(alpha: 0.4) : p.border),
      ),
      child: Text(
        g.done ? '✓ ${g.label}' : '${g.label}${g.detail == null ? '' : ' ${g.detail}'}',
        style: TextStyle(color: g.done ? p.good : p.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _GameButton extends StatelessWidget {
  const _GameButton({required this.unlocked, required this.left, this.onPlayed});
  final bool unlocked;
  final int left;
  final VoidCallback? onPlayed;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (!unlocked) {
      return Tooltip(
        message: 'Finish today\'s goals to unlock Lantern Lift',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(99)),
          child: Text('🔒 $left left', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: const LinearGradient(colors: [Color(0xFFFFB347), Color(0xFFFF7A3D)]),
          boxShadow: const [BoxShadow(color: Color(0x55FF9F1C), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => const LanternScreen()));
            onPlayed?.call();
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text('🏮 Play', style: TextStyle(color: Color(0xFF2A1600), fontSize: 13, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    );
  }
}

/// A slim XP bar in the accent gradient.
class XpBar extends StatelessWidget {
  const XpBar(this.value, {super.key, this.height = 8});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Container(
        height: height,
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(height)),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: math.max(v, 0.02),
          child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(height), gradient: LinearGradient(colors: [p.accent, p.accent2]))),
        ),
      ),
    );
  }
}

/// The life score as a gradient ring with the number inside.
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 74});
  final int? score;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: (score ?? 0) / 100),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(v, p.surface2, [p.accent, p.accent2, const Color(0xFF20C997), p.accent]),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(score == null ? '—' : '${(v * 100).round()}', style: TextStyle(color: p.text, fontSize: size * 0.32, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1)),
              Text('life score', style: TextStyle(color: p.muted, fontSize: size * 0.12, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.track, this.colors);
  final double value;
  final Color track;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final lw = size.width * 0.09;
    final rect = (Offset.zero & size).deflate(lw / 2);
    canvas.drawArc(rect, 0, math.pi * 2, false, Paint()..style = PaintingStyle.stroke..strokeWidth = lw..color = track);
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = lw
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(colors: colors, transform: const GradientRotation(-math.pi / 2)).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.value != value || old.track != track;
}
