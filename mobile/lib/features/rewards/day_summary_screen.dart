import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../coach/coach_data.dart';
import '../habits/habits_store.dart';
import '../streaks/streaks.dart';
import 'day_card.dart';
import 'day_hero.dart';
import 'lantern_screen.dart';
import 'rewards_calc.dart';
import 'rewards_screen.dart';
import 'rewards_store.dart';

/// Opens the "your day" summary after a check-in is saved.
Future<void> showDaySummary(BuildContext context, HabitsStore habits) =>
    Navigator.push(context, PageRouteBuilder(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, _, _) => DaySummaryScreen(habits: habits),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child)),
    ));

/// After the check-in: XP earned, today's goals, streak, a little confetti,
/// tomorrow's preview, Lantern Lift if the day is done, and a share card.
class DaySummaryScreen extends StatefulWidget {
  const DaySummaryScreen({super.key, required this.habits});
  final HabitsStore habits;

  @override
  State<DaySummaryScreen> createState() => _DaySummaryScreenState();
}

class _DaySummaryScreenState extends State<DaySummaryScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _confetti = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  RewardsSnapshot? _s;
  int? _streak;
  int? _mood;
  int? _life;
  String? _name;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        RewardsStore.instance.refresh(widget.habits),
        Api.instance.entry(todayIso()),
        Api.instance.profile(),
      ]);
      if (!mounted) return;
      setState(() {
        _s = r[0] as RewardsSnapshot;
        _mood = (r[1] as DailyEntry).rating('mood');
        _name = (r[2] as Profile).name.split(' ').first;
      });
      HapticFeedback.mediumImpact();
      _confetti.forward(from: 0);
      // Nice to have: streak and life score fill in when they arrive.
      // Tonight's check-in is saved, so the streak is at least today.
      loadCheckinStreak().then((s) => mounted ? setState(() => _streak = math.max(1, s.streak)) : null, onError: (_) {});
      loadWeekScores(weeks: 1).then((r) => mounted ? setState(() => _life = r.$1.last.score) : null, onError: (_) {});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = _s;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Aurora(
        child: Stack(children: [
          SafeArea(
            child: s == null
                ? Center(child: _error == null ? const CircularProgressIndicator() : Text('Saved. Pull Today down to refresh.', style: TextStyle(color: p.muted)))
                : ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 40), children: _body(context, s)),
          ),
          Positioned.fill(child: IgnorePointer(child: AnimatedBuilder(animation: _confetti, builder: (_, _) => CustomPaint(painter: _Confetti(_confetti.value, [p.accent, p.accent2, const Color(0xFF20C997), const Color(0xFFFFB347), const Color(0xFFFF6FA5)]))))),
        ]),
      ),
    );
  }

  List<Widget> _body(BuildContext context, RewardsSnapshot s) {
    final p = context.pal;
    const faces = ['😞', '🙁', '😐', '🙂', '😄'];
    final name = (_name ?? '').isEmpty ? '' : ', $_name';
    final headline = s.complete ? 'Beautifully done$name' : 'Nice check-in$name';
    final left = s.goals.where((g) => !g.done).map((g) => g.label.toLowerCase()).toList();
    return [
      Align(alignment: Alignment.topRight, child: IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: Icon(Icons.close, color: p.muted))),
      Text(longDate(todayIso()).toUpperCase(), textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
      const SizedBox(height: 4),
      Text(headline, textAlign: TextAlign.center, style: AppType.scriptHeading(44, p.text)),
      const SizedBox(height: 6),
      Text(
        s.complete ? 'Every goal done today. The lanterns are waiting.' : 'Just ${left.join(' and ')} left to finish the day.',
        textAlign: TextAlign.center,
        style: TextStyle(color: p.muted, fontSize: 14),
      ),
      const SizedBox(height: 18),
      GlassCard(
        padding: const EdgeInsets.all(18),
        child: Column(children: [
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: 0, end: s.todayXp),
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => LinearGradient(colors: [p.accent, p.accent2]).createShader(r),
              child: Text('+$v XP', style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800, letterSpacing: -1.5, height: 1.1)),
            ),
          ),
          Text('earned today', style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 14),
          Row(children: [
            Text('Level ${s.level.level}', style: TextStyle(color: p.text, fontWeight: FontWeight.w800)),
            const SizedBox(width: 6),
            Text(s.level.title, style: AppType.scriptHeading(20, p.accent2)),
            const Spacer(),
            Text('${s.level.toNext} XP to go', style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 8),
          XpBar(s.level.progress, height: 10),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _tile(p, _streak == null ? '—' : '🔥 $_streak', 'day streak')),
        const SizedBox(width: 10),
        Expanded(child: _tile(p, _mood == null ? '—' : faces[(_mood! - 1).clamp(0, 4)], 'mood')),
        const SizedBox(width: 10),
        Expanded(child: _tile(p, _life == null ? '—' : '$_life', 'life score')),
      ]),
      const SizedBox(height: 12),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle('Today\'s goals', trailing: Text('${s.goalsDone}/${s.goals.length}', style: TextStyle(color: p.muted))),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final g in s.goals) GoalChip(g)]),
          if (s.badges.any((b) => b.earned)) ...[
            const SizedBox(height: 14),
            Text('Badges this week', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final b in s.badges.where((b) => b.earned)) Pill('${b.emoji} ${b.title}'),
            ]),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      GlassCard(
        child: Row(children: [
          const Text('🌅', style: TextStyle(fontSize: 28)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tomorrow', style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
              Text(
                [
                  if ((s.focus ?? '').isNotEmpty) 'Focus: ${s.focus}',
                  if (s.tomorrowHabits > 0) '${s.tomorrowHabits} habit${s.tomorrowHabits == 1 ? '' : 's'} due',
                  'Check in again for +${Xp.checkin} XP',
                ].join(' · '),
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 20),
      if (s.complete) ...[
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFB347), foregroundColor: const Color(0xFF2A1600), minimumSize: const Size(0, 54), shape: const StadiumBorder()),
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => const LanternScreen()));
            if (mounted) setState(() => _s = RewardsStore.instance.last ?? _s);
          },
          icon: const Text('🏮', style: TextStyle(fontSize: 18)),
          label: Text(s.playedToday ? 'Play Lantern Lift again' : 'Play Lantern Lift', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 10),
      ],
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), shape: const StadiumBorder()),
            onPressed: () => shareDayCard(s, streak: _streak, mood: _mood, lifeScore: _life),
            icon: const Icon(Icons.ios_share, size: 18),
            label: const Text('Share my day'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), shape: const StadiumBorder()),
            onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RewardsScreen(habits: widget.habits))),
            child: const Text('Rewards'),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
    ];
  }

  Widget _tile(Palette p, String value, String label) => GlassCard(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(children: [
          FittedBox(child: Text(value, style: TextStyle(color: p.text, fontSize: 24, fontWeight: FontWeight.w800))),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// A one-shot burst of confetti from the top, falling and fading.
class _Confetti extends CustomPainter {
  _Confetti(this.t, this.colors);
  final double t;
  final List<Color> colors;

  static final _bits = List.generate(90, (i) {
    final r = math.Random(i * 131 + 7);
    return (r.nextDouble(), r.nextDouble() * 0.35, 0.5 + r.nextDouble() * 0.9, r.nextDouble() * math.pi * 2, r.nextDouble() * 8 - 4, i);
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    for (final (x0, delay, speed, rot0, spin, i) in _bits) {
      final lt = ((t - delay * 0.5) / (1 - delay * 0.5)).clamp(0.0, 1.0);
      if (lt <= 0) continue;
      final x = (x0 + math.sin(lt * 6 + rot0) * 0.04) * size.width;
      final y = -20 + lt * speed * size.height * 1.1;
      final a = (1 - math.max(0.0, (lt - 0.7) / 0.3)).clamp(0.0, 1.0).toDouble();
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rot0 + spin * lt);
      final paint = Paint()..color = colors[i % colors.length].withValues(alpha: a);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 3.5, paint);
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-5, -2.5, 10, 5), const Radius.circular(1.5)), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _Confetti old) => old.t != t;
}
