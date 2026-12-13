import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import 'lantern_game.dart';
import 'rewards_calc.dart';
import 'rewards_store.dart';

/// The Lantern Lift screen: a start card, 30 seconds of play, then tonight's sky.
class LanternScreen extends StatefulWidget {
  const LanternScreen({super.key, this.autostart = false});
  final bool autostart;

  @override
  State<LanternScreen> createState() => _LanternScreenState();
}

enum _Phase { intro, playing, done }

class _LanternScreenState extends State<LanternScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  LanternGame _game = LanternGame();
  _Phase _phase = _Phase.intro;
  Duration _last = Duration.zero;
  int _gained = 0;
  bool _newBest = false;
  final _popups = <(Offset, String, double)>[];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    if (widget.autostart) WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _start() {
    setState(() {
      _game = LanternGame();
      _phase = _Phase.playing;
      _popups.clear();
      _last = Duration.zero;
    });
    _ticker
      ..stop()
      ..start();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (_phase == _Phase.playing) {
      _game.tick(dt);
      _popups.removeWhere((p) => _game.time - p.$3 > 0.8);
      if (_game.over) _finish();
    }
    setState(() {});
  }

  Future<void> _finish() async {
    _phase = _Phase.done;
    _popups.clear();
    final before = RewardsStore.instance.gameBest;
    _newBest = _game.score > before && before > 0;
    HapticFeedback.mediumImpact();
    final gained = await RewardsStore.instance.recordGame(_game.score);
    if (mounted) setState(() => _gained = gained);
  }

  void _tap(TapDownDetails d) {
    if (_phase != _Phase.playing) return;
    final pts = _game.tap(d.localPosition);
    if (pts == null) return;
    HapticFeedback.lightImpact();
    _popups.add((d.localPosition, '+$pts${_game.multiplier > 1 ? '  ×${_game.multiplier}' : ''}', _game.time));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0A1F),
      body: LayoutBuilder(builder: (context, box) {
        _game.size = box.biggest;
        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: _tap,
              child: CustomPaint(painter: _SkyPainter(_game, _phase == _Phase.done ? 1 : 0)),
            ),
          ),
          for (final (pos, label, at) in _popups)
            Positioned(
              left: pos.dx - 40,
              top: pos.dy - 30 - (_game.time - at) * 60,
              width: 80,
              child: IgnorePointer(
                child: Opacity(
                  opacity: (1 - (_game.time - at) / 0.8).clamp(0.0, 1.0),
                  child: Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFE7A3), fontWeight: FontWeight.w800, fontSize: 18, shadows: [Shadow(color: Color(0xAAFF9F1C), blurRadius: 12)])),
                ),
              ),
            ),
          SafeArea(child: _overlay(context)),
        ]);
      }),
    );
  }

  Widget _overlay(BuildContext context) => switch (_phase) {
        _Phase.intro => _intro(context),
        _Phase.playing => _hud(),
        _Phase.done => _results(context),
      };

  Widget _closeButton(BuildContext context) => IconButton(
        tooltip: 'Close',
        onPressed: () => Navigator.maybePop(context),
        icon: const Icon(Icons.close, color: Colors.white70),
      );

  Widget _hud() {
    final g = _game;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(children: [
        Row(children: [
          Text('${g.score}', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1)),
          const SizedBox(width: 10),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: g.comboLive && g.combo >= 2 ? 1 : 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0x33FFB347), borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0x66FFB347))),
              child: Text('${g.combo} combo · ×${g.multiplier}', style: const TextStyle(color: Color(0xFFFFD08A), fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ),
          const Spacer(),
          Text('${g.left.ceil()}s', style: const TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: LinearProgressIndicator(value: g.left / g.duration, minHeight: 5, backgroundColor: Colors.white12, color: const Color(0xFFFFB347)),
        ),
      ]),
    );
  }

  Widget _intro(BuildContext context) {
    final best = RewardsStore.instance.gameBest;
    final played = RewardsStore.instance.last?.playedToday ?? false;
    return Column(children: [
      Align(alignment: Alignment.topRight, child: _closeButton(context)),
      const Spacer(),
      Text('Lantern Lift', style: AppType.scriptHeading(56, const Color(0xFFFFE7A3), shadows: const [Shadow(color: Color(0xAAFF9F1C), blurRadius: 24)])),
      const SizedBox(height: 10),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 36),
        child: Text(
          'You finished today. Tap the lanterns to light them, and each one becomes a star in tonight\'s sky.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 15, height: 1.4),
        ),
      ),
      const SizedBox(height: 18),
      const Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
        _Hint('🏮', 'Lantern · 10'),
        _Hint('✨', 'Gold · 30'),
        _Hint('🌸', 'Blossom · +2s'),
        _Hint('⚡', 'Quick taps · up to ×5'),
      ]),
      const SizedBox(height: 26),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFB347), foregroundColor: const Color(0xFF2A1600), minimumSize: const Size(200, 54), shape: const StadiumBorder()),
        onPressed: _start,
        child: const Text('Light the sky', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(height: 12),
      Text(
        [if (best > 0) 'Best $best', played ? 'Today\'s bonus XP is in. Play for fun!' : 'First game today earns up to ${Xp.gameMax} XP'].join(' · '),
        style: const TextStyle(color: Colors.white54, fontSize: 13),
      ),
      const Spacer(flex: 2),
    ]);
  }

  Widget _results(BuildContext context) {
    final g = _game;
    return Column(children: [
      Align(alignment: Alignment.topRight, child: _closeButton(context)),
      const Spacer(flex: 3),
      Text('Tonight\'s sky', style: AppType.scriptHeading(48, const Color(0xFFFFE7A3), shadows: const [Shadow(color: Color(0xAAFF9F1C), blurRadius: 24)])),
      const SizedBox(height: 6),
      Text('${g.score}', style: const TextStyle(color: Colors.white, fontSize: 64, fontWeight: FontWeight.w800, letterSpacing: -2, height: 1.1)),
      Text(
        [
          '${g.lanternsLit} lanterns lit',
          if (g.bestCombo >= 3) 'best combo ${g.bestCombo}',
          if (_newBest) 'new best!',
        ].join(' · '),
        style: const TextStyle(color: Colors.white70, fontSize: 15),
      ),
      const SizedBox(height: 14),
      AnimatedOpacity(
        duration: const Duration(milliseconds: 400),
        opacity: _gained > 0 ? 1 : 0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: const Color(0x33FFB347), borderRadius: BorderRadius.circular(99)),
          child: Text('+$_gained XP', style: const TextStyle(color: Color(0xFFFFD08A), fontWeight: FontWeight.w800, fontSize: 15)),
        ),
      ),
      const Spacer(),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white30), minimumSize: const Size(0, 52), shape: const StadiumBorder()),
              onPressed: _start,
              child: const Text('Play again'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFB347), foregroundColor: const Color(0xFF2A1600), minimumSize: const Size(0, 52), shape: const StadiumBorder()),
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Done'),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.emoji, this.label);
  final String emoji;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(99), border: Border.all(color: Colors.white12)),
        child: Text('$emoji  $label', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

/// Night sky, lanterns, sparks and the stars you've lit. [ending] joins the
/// stars into a constellation on the results screen.
class _SkyPainter extends CustomPainter {
  _SkyPainter(this.g, this.ending);
  final LanternGame g;
  final double ending;

  static final _bgStars = List.generate(70, (i) {
    final r = math.Random(i * 7919);
    return (r.nextDouble(), r.nextDouble() * 0.8, r.nextDouble() * 1.4 + 0.4, r.nextDouble() * math.pi * 2);
  });

  static const _paper = [Color(0xFFFFB347), Color(0xFFFF7A3D)];
  static const _gold = [Color(0xFFFFF1A8), Color(0xFFFFC93C)];
  static const _blossom = [Color(0xFFFFB3D1), Color(0xFFFF6FA5)];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B0A1F), Color(0xFF1E1550), Color(0xFF4A2A6B), Color(0xFF9C4A5A)],
          stops: [0, 0.45, 0.8, 1],
        ).createShader(rect),
    );
    // Distant hills.
    final hills = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 10; x += 10) {
      hills.lineTo(x, h * 0.9 - math.sin(x / w * math.pi * 2.2) * h * 0.025 - math.sin(x / w * 7) * h * 0.01);
    }
    hills
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(hills, Paint()..color = const Color(0xFF140E2C));

    final t = g.time;
    for (final (x, y, r, ph) in _bgStars) {
      final a = 0.35 + 0.35 * math.sin(t * 2 + ph);
      canvas.drawCircle(Offset(x * w, y * h), r * 0.8, Paint()..color = Colors.white.withValues(alpha: a));
    }

    // Lit stars; at the end the brightest dozen join into a constellation,
    // each to its nearest neighbour so the lines stay short.
    if (ending > 0 && g.stars.length > 1) {
      final pts = [...g.stars.where((s) => s.gold), ...g.stars.where((s) => !s.gold)].take(12).map((s) => Offset(s.x * w, s.y * h)).toList();
      final line = Paint()
        ..color = const Color(0x55FFE7A3)
        ..strokeWidth = 1.2
        ..style = PaintingStyle.stroke;
      final joined = <Offset>[pts.first];
      final rest = pts.skip(1).toList();
      while (rest.isNotEmpty) {
        final last = joined.last;
        rest.sort((a, b) => (a - last).distance.compareTo((b - last).distance));
        final next = rest.removeAt(0);
        if ((next - last).distance < w * 0.35) canvas.drawLine(last, next, line);
        joined.add(next);
      }
    }
    for (final s in g.stars) {
      final age = (t - s.at).clamp(0.0, 1.0);
      final c = Offset(s.x * w, s.y * h);
      final rr = (s.gold ? 3.6 : 2.6) * (0.5 + age * 0.5);
      canvas.drawCircle(c, rr * 4, Paint()..color = (s.gold ? const Color(0xFFFFE07A) : const Color(0xFFFFF4D6)).withValues(alpha: 0.18 * age)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      _sparkle(canvas, c, rr * 2.2, (s.gold ? const Color(0xFFFFE07A) : Colors.white).withValues(alpha: 0.4 + 0.6 * age));
    }

    // Lanterns (gone once the round is over).
    final r = LanternGame.radius * w;
    for (final l in ending > 0 ? const <Lantern>[] : g.lanterns) {
      final p = g.posOf(l);
      final c = Offset(p.dx * w, p.dy * h);
      final colors = switch (l.kind) { LanternKind.gold => _gold, LanternKind.blossom => _blossom, LanternKind.paper => _paper };
      final lit = l.lit ? ((t - l.litAt!) / 0.6).clamp(0.0, 1.0) : 0.0;
      final glow = 0.35 + lit * 0.6 + 0.08 * math.sin(t * 6 + l.phase);
      canvas.drawCircle(c, r * (1.5 + lit * 1.2), Paint()..color = colors[1].withValues(alpha: glow * 0.4)..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.8));
      final body = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: r * 1.6, height: r * 2.0), Radius.circular(r * 0.7));
      canvas.drawRRect(
        body,
        Paint()
          ..shader = RadialGradient(center: const Alignment(0, 0.25), colors: [Color.lerp(colors[0], Colors.white, 0.12 + lit * 0.55)!, colors[1]], radius: 0.75).createShader(body.outerRect),
      );
      // Ribs and caps.
      final rib = Paint()
        ..color = const Color(0x33000000)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      canvas.drawLine(c.translate(0, -r * 0.95), c.translate(0, r * 0.95), rib);
      canvas.drawOval(Rect.fromCenter(center: c, width: r * 0.9, height: r * 2.0), rib);
      final cap = Paint()..color = const Color(0xFF3A2320);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c.translate(0, -r * 1.02), width: r * 0.8, height: r * 0.22), Radius.circular(r * 0.1)), cap);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c.translate(0, r * 1.02), width: r * 0.8, height: r * 0.22), Radius.circular(r * 0.1)), cap);
      // Flame.
      canvas.drawCircle(c.translate(0, r * 0.4), r * (0.16 + lit * 0.2), Paint()..color = const Color(0xFFFFF3C4).withValues(alpha: 0.55 + lit * 0.45)..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08));
      if (l.kind == LanternKind.blossom) _sparkle(canvas, c.translate(r * 0.95, -r * 0.9), r * 0.45, const Color(0xFFFFE3EF));
      if (l.kind == LanternKind.gold) _sparkle(canvas, c.translate(-r * 0.95, -r * 0.9), r * 0.45, const Color(0xFFFFFBE0));
    }

    // Sparks.
    for (final s in g.sparks) {
      final age = ((t - s.born) / 0.9).clamp(0.0, 1.0);
      canvas.drawCircle(Offset(s.x * w, s.y * h), 2.4 * (1 - age) + 0.5, Paint()..color = (s.gold ? const Color(0xFFFFE07A) : const Color(0xFFFFC38A)).withValues(alpha: 1 - age));
    }
  }

  void _sparkle(Canvas c, Offset at, double size, Color color) {
    final p = Path()
      ..moveTo(at.dx, at.dy - size)
      ..quadraticBezierTo(at.dx, at.dy, at.dx + size, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + size)
      ..quadraticBezierTo(at.dx, at.dy, at.dx - size, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - size)
      ..close();
    c.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SkyPainter old) => true;
}
