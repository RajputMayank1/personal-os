import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import 'cairn_calc.dart';

/// A domain's base hue (Health teal, Focus indigo, Money violet, Mood amber).
Color cairnHue(CairnDomain d, bool dark) => switch (d) {
      CairnDomain.health => dark ? const Color(0xFF2DD4BF) : const Color(0xFF14B8A6),
      CairnDomain.focus => dark ? const Color(0xFF818CF8) : const Color(0xFF6366F1),
      CairnDomain.money => dark ? const Color(0xFFA78BFA) : const Color(0xFF8B5CF6),
      CairnDomain.mood => dark ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B),
    };

const cairnDomainLabel = {
  CairnDomain.health: 'Health',
  CairnDomain.focus: 'Focus',
  CairnDomain.money: 'Money',
  CairnDomain.mood: 'Mood',
};

/// How a stone arrives: already there, the shelf's first load (a short
/// 14px settle), or ticked just now (a 20px drop and a light tap).
enum _Arrival { none, intro, live }

/// One day's cairn: frosted pebbles, widest at the bottom, in the order the
/// habits were ticked. Animates stones in and out as [stones] changes.
class CairnStack extends StatefulWidget {
  const CairnStack({super.key, required this.stones, this.complete = false, this.height = 96, this.intro = false, this.introDelay = Duration.zero, this.scale = 1});
  final List<CairnStone> stones;

  /// Every scheduled habit is done: the top stone wears a soft halo.
  final bool complete;
  final double height;

  /// Play the load-in on first build (the shelf staggers this per day).
  final bool intro;
  final Duration introDelay;

  /// Draw larger, for the check-in moment.
  final double scale;

  @override
  State<CairnStack> createState() => _CairnStackState();
}

class _Entry {
  _Entry(this.stone, this.arrival, this.delay);
  CairnStone stone;
  _Arrival arrival;
  Duration delay;
  bool leaving = false;
  int lastIndex = 0;
}

class _CairnStackState extends State<CairnStack> {
  late List<_Entry> _entries;

  @override
  void initState() {
    super.initState();
    var i = 0;
    _entries = [
      for (final s in widget.stones) _Entry(s, widget.intro ? _Arrival.intro : _Arrival.none, widget.introDelay + Duration(milliseconds: 35 * i++)),
    ];
  }

  @override
  void didUpdateWidget(CairnStack old) {
    super.didUpdateWidget(old);
    final next = {for (final s in widget.stones) s.habitId: s};
    for (final e in _entries) {
      if (!next.containsKey(e.stone.habitId)) e.leaving = true;
    }
    final kept = {for (final e in _entries) if (!e.leaving) e.stone.habitId: e};
    final leaving = _entries.where((e) => e.leaving).toList();
    _entries = [
      for (final s in widget.stones)
        if (kept[s.habitId] case final e?) (e..stone = s) else _Entry(s, _Arrival.live, Duration.zero),
      ...leaving,
    ];
  }

  void _gone(_Entry e) {
    if (mounted) setState(() => _entries.remove(e));
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final k = widget.scale;
    final live = _entries.where((e) => !e.leaving).toList();
    final shown = live.take(cairnMaxVisible).toList();
    for (var i = 0; i < shown.length; i++) {
      shown[i].lastIndex = i;
    }
    final overflow = live.length > cairnMaxVisible;
    final top = shown.isEmpty ? null : shown.last;
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(builder: (context, box) {
        final cx = box.maxWidth / 2;
        Widget place(_Entry e, int i) {
          final (w, h, dx) = cairnShape[i];
          return AnimatedPositioned(
            key: ValueKey(e.stone.habitId),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOutCubic,
            left: cx + dx * k - w * k / 2,
            bottom: cairnStoneBottom(i) * k,
            width: w * k,
            height: h * k,
            child: _Stone(
              hue: cairnHue(e.stone.domain, dark),
              dark: dark,
              halo: widget.complete && identical(e, top),
              arrival: e.arrival,
              delay: e.delay,
              leaving: e.leaving,
              onLanded: () => e.arrival = _Arrival.none,
              onGone: () => _gone(e),
            ),
          );
        }

        return Stack(clipBehavior: Clip.none, children: [
          if (live.isEmpty)
            Positioned(
              left: cx - 14 * k,
              bottom: 0,
              width: 28 * k,
              height: 8 * k,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 260),
                builder: (_, t, _) => Opacity(opacity: t, child: CustomPaint(painter: _DashedCapsule(context.pal.text.withValues(alpha: 0.14)))),
              ),
            ),
          for (var i = 0; i < shown.length; i++) place(shown[i], i),
          for (final e in _entries.where((e) => e.leaving))
            if (e.lastIndex < cairnMaxVisible) place(e, e.lastIndex),
          if (overflow && top != null)
            Positioned(
              key: const ValueKey('spark'),
              left: cx - 3 * k,
              bottom: (cairnStoneBottom(cairnMaxVisible) - cairnGap + 6) * k,
              width: 6 * k,
              height: 6 * k,
              child: _Spark(color: cairnHue(top.stone.domain, dark)),
            ),
        ]);
      }),
    );
  }
}

class _Stone extends StatefulWidget {
  const _Stone({required this.hue, required this.dark, required this.halo, required this.arrival, required this.delay, required this.leaving, required this.onLanded, required this.onGone});
  final Color hue;
  final bool dark;
  final bool halo;
  final _Arrival arrival;
  final Duration delay;
  final bool leaving;
  final VoidCallback onLanded;
  final VoidCallback onGone;

  @override
  State<_Stone> createState() => _StoneState();
}

class _StoneState extends State<_Stone> with TickerProviderStateMixin {
  late final AnimationController _in;
  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  late final double _drop;

  @override
  void initState() {
    super.initState();
    final live = widget.arrival == _Arrival.live;
    _drop = live ? 20 : 14;
    _in = AnimationController(vsync: this, duration: Duration(milliseconds: live ? 320 : 260), value: widget.arrival == _Arrival.none ? 1 : 0);
    if (widget.arrival != _Arrival.none) {
      Future.delayed(widget.delay, () {
        if (!mounted) return;
        _in.forward().then((_) {
          if (!mounted) return;
          if (live) HapticFeedback.lightImpact();
          widget.onLanded();
        });
      });
    }
    if (widget.leaving) _leave();
  }

  @override
  void didUpdateWidget(_Stone old) {
    super.didUpdateWidget(old);
    if (widget.leaving && !old.leaving) _leave();
  }

  void _leave() => _out.forward().then((_) => widget.onGone());

  @override
  void dispose() {
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hue = widget.hue;
    final (a, b) = widget.dark ? (0.38, 0.22) : (0.28, 0.18);
    final stone = AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [hue.withValues(alpha: a), hue.withValues(alpha: b)]),
        border: Border.all(color: hue.withValues(alpha: 0.45)),
        boxShadow: widget.halo ? [BoxShadow(color: hue.withValues(alpha: 0.35), blurRadius: 10, spreadRadius: 1)] : const [],
      ),
    );
    return AnimatedBuilder(
      animation: Listenable.merge([_in, _out]),
      builder: (_, child) {
        final t = Curves.easeOutCubic.transform(_in.value);
        final o = Curves.easeOut.transform(_out.value);
        return Transform.translate(
          offset: Offset(0, -_drop * (1 - t) - 8 * o),
          child: Opacity(opacity: (t * (1 - o)).clamp(0, 1), child: child),
        );
      },
      child: stone,
    );
  }
}

/// The 7th stone and beyond: a small glowing spark instead of more height.
class _Spark extends StatelessWidget {
  const _Spark({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => Opacity(
          opacity: t,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.85),
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 8, spreadRadius: 1)],
            ),
          ),
        ),
      );
}

/// A rest day: a faint dashed outline where a stone would sit.
class _DashedCapsule extends CustomPainter {
  _DashedCapsule(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2)).deflate(0.5);
    final path = Path()..addRRect(r);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 5) {
        canvas.drawPath(m.extractPath(d, (d + 2.5).clamp(0, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedCapsule old) => old.color != color;
}
