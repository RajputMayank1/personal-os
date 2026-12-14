import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Pieces of the "Dusk" look: glowing dot-matrix numbers, pill progress,
/// status and coach chips, a sleep gauge and a glass of water.

/// 5×7 dot-matrix glyphs, one string per row ('1' = lit).
const _glyphs = <String, List<String>>{
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '3': ['11111', '00010', '00100', '00010', '00001', '10001', '01110'],
  '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  ':': ['0', '0', '1', '0', '1', '0', '0'],
  '.': ['0', '0', '0', '0', '0', '0', '1'],
  '-': ['000', '000', '000', '111', '000', '000', '000'],
  ' ': ['00', '00', '00', '00', '00', '00', '00'],
};

/// A number drawn as glowing dots, like an LED board ("9:15", "5", "2").
class DotDigits extends StatelessWidget {
  const DotDigits(this.text, {super.key, this.height = 40, this.color, this.glow = true});
  final String text;
  final double height;
  final Color? color;
  final bool glow;

  static int _cols(String text) {
    var n = 0;
    for (final ch in text.split('')) {
      n += (_glyphs[ch] ?? _glyphs[' ']!).first.length + 1;
    }
    return math.max(0, n - 1);
  }

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.pal.accent;
    final pitch = height / 7;
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: CustomPaint(size: Size(_cols(text) * pitch, height), painter: _DotPainter(text, c, glow)),
    );
  }
}

class _DotPainter extends CustomPainter {
  _DotPainter(this.text, this.color, this.glow);
  final String text;
  final Color color;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final pitch = size.height / 7;
    final r = pitch * 0.38;
    final on = Paint()..color = color;
    final off = Paint()..color = color.withValues(alpha: 0.09);
    final halo = Paint()
      ..color = color.withValues(alpha: 0.45)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, pitch * 0.6);
    var x0 = 0.0;
    for (final ch in text.split('')) {
      final g = _glyphs[ch] ?? _glyphs[' ']!;
      for (var row = 0; row < 7; row++) {
        for (var col = 0; col < g[row].length; col++) {
          final c = Offset(x0 + col * pitch + pitch / 2, row * pitch + pitch / 2);
          if (g[row][col] == '1') {
            if (glow) canvas.drawCircle(c, r * 1.4, halo);
            canvas.drawCircle(c, r, on);
          } else if (ch != ' ' && ch != ':' && ch != '.') {
            canvas.drawCircle(c, r * 0.8, off);
          }
        }
      }
      x0 += (g.first.length + 1) * pitch;
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.text != text || old.color != color || old.glow != glow;
}

/// A rounded progress pill that glows pink to lavender as it fills.
class PillProgress extends StatelessWidget {
  const PillProgress({super.key, required this.value, this.height = 10, this.segments});
  final double value;
  final double height;

  /// Draw this many separate pills (one a glass) instead of one bar.
  final int? segments;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = value.clamp(0.0, 1.0);
    final track = p.text.withValues(alpha: 0.08);
    final grad = LinearGradient(colors: [p.accent, p.accent2]);
    final n = segments;
    if (n != null && n > 1 && n <= 16) {
      final lit = v * n;
      return Row(children: [
        for (var i = 0; i < n; i++) ...[
          if (i > 0) SizedBox(width: height * 0.4),
          Expanded(
            child: Container(
              height: height * 0.6,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(height), color: track),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (lit - i).clamp(0.0, 1.0),
                child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(height), gradient: grad)),
              ),
            ),
          ),
        ],
      ]);
    }
    return Container(
      height: height,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(height), color: track),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: v),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: t,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(height),
              gradient: grad,
              boxShadow: [BoxShadow(color: p.accent.withValues(alpha: 0.45), blurRadius: 12)],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Getting there", "Done" and friends, from how far along today is.
class StatusChip extends StatelessWidget {
  const StatusChip(this.fraction, {super.key});
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (label, icon, color) = fraction >= 1
        ? ('Done', Icons.check_rounded, p.good)
        : fraction >= 0.5
            ? ('Getting there', Icons.trending_up_rounded, p.text)
            : fraction > 0
                ? ('Just started', Icons.trending_up_rounded, p.muted)
                : ('Not yet', Icons.radio_button_unchecked, p.faint);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: p.text.withValues(alpha: 0.06), border: Border.all(color: p.text.withValues(alpha: 0.10))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// A small pill with a glowing orb: "AI sleep coach". Opens the coach.
class CoachChip extends StatelessWidget {
  const CoachChip(this.label, {super.key, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: p.text.withValues(alpha: 0.07), border: Border.all(color: p.text.withValues(alpha: 0.12))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [Colors.white, p.accent, p.accent2], stops: const [0, 0.45, 1], center: const Alignment(-0.3, -0.4)),
                boxShadow: [BoxShadow(color: p.accent.withValues(alpha: 0.6), blurRadius: 8)],
              ),
            ),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: p.text, fontSize: 11.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

/// A half-moon of ticks that light up towards your sleep goal.
class SleepGauge extends StatelessWidget {
  const SleepGauge({super.key, required this.fraction, this.size = 150, required this.child});
  final double fraction;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      width: size,
      height: size * 0.72,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: fraction.clamp(0.0, 1.2)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, t, c) => CustomPaint(painter: _GaugePainter(t, p.accent, p.accent2, p.text), child: c),
        child: Align(alignment: const Alignment(0, 0.55), child: child),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.t, this.a, this.b, this.ink);
  final double t;
  final Color a, b, ink;

  static const _ticks = 36;
  static const _start = math.pi * 0.85, _sweep = math.pi * 1.3;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.width / 2);
    final outer = size.width / 2 - 4;
    final inner = outer - size.width * 0.12;
    final lit = (t.clamp(0.0, 1.0) * _ticks).round();
    for (var i = 0; i <= _ticks; i++) {
      final ang = _start + _sweep * i / _ticks;
      final dir = Offset(math.cos(ang), math.sin(ang));
      final on = i <= lit && t > 0;
      final long = i % 6 == 0;
      final paint = Paint()
        ..strokeWidth = long ? 3 : 2
        ..strokeCap = StrokeCap.round
        ..color = on ? Color.lerp(b, a, i / _ticks)! : ink.withValues(alpha: 0.14);
      if (on) {
        canvas.drawLine(c + dir * (long ? inner - 3 : inner), c + dir * outer, Paint()
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = paint.color.withValues(alpha: 0.25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      }
      canvas.drawLine(c + dir * (long ? inner - 3 : inner), c + dir * outer, paint);
    }
    // The goal mark at the end of the arc.
    final end = Offset(math.cos(_start + _sweep), math.sin(_start + _sweep));
    canvas.drawCircle(c + end * (outer + 1), 4, Paint()..color = t >= 1 ? a : ink.withValues(alpha: 0.35));
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.t != t || old.a != a || old.b != b || old.ink != ink;
}

/// A tumbler that fills with water.
class WaterGlass extends StatelessWidget {
  const WaterGlass({super.key, required this.fraction, this.width = 74});
  final double fraction;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      width: width,
      height: width * 1.3,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: fraction.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutBack,
        builder: (context, t, _) => CustomPaint(painter: _GlassPainter(t.clamp(0.0, 1.0), p.text)),
      ),
    );
  }
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.t, this.ink);
  final double t;
  final Color ink;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final inset = w * 0.1;
    Path cup(double top) => Path()
      ..moveTo(0, top)
      ..lineTo(w, top)
      ..lineTo(w - inset, h - 6)
      ..quadraticBezierTo(w - inset, h, w - inset - 6, h)
      ..lineTo(inset + 6, h)
      ..quadraticBezierTo(inset, h, inset, h - 6)
      ..close();
    final body = cup(0);
    // Glass body.
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(colors: [ink.withValues(alpha: 0.10), ink.withValues(alpha: 0.03), ink.withValues(alpha: 0.12)]).createShader(Offset.zero & s),
    );
    // Water.
    if (t > 0) {
      final level = (h - 8) * (1 - t) + 4;
      canvas.save();
      canvas.clipPath(body);
      canvas.drawRect(
        Rect.fromLTRB(0, level, w, h),
        Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF8FD3FF), Color(0xFF3D8BFF)]).createShader(Rect.fromLTRB(0, level, w, h)),
      );
      canvas.drawOval(Rect.fromLTRB(2, level - 4, w - 2, level + 4), Paint()..color = const Color(0xFFBFE6FF));
      canvas.restore();
    }
    // Rim, outline and a shine.
    canvas.drawPath(body, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = ink.withValues(alpha: 0.35));
    canvas.drawOval(Rect.fromLTRB(0, -4, w, 4), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = ink.withValues(alpha: 0.30));
    canvas.drawLine(Offset(w * 0.2, h * 0.12), Offset(w * 0.26, h * 0.82), Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.28));
  }

  @override
  bool shouldRepaint(_GlassPainter old) => old.t != t || old.ink != ink;
}
