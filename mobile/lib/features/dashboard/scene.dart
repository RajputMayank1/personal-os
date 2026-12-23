import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';

/// Whether the dashboard sits over the mountains (the default) or the app's
/// plain canvas. Remembered on this device.
class SceneChoice {
  SceneChoice._();
  static const _key = 'dashboard_scene';
  static final on = ValueNotifier(true);

  static Future<void> load() async {
    try {
      on.value = (await SharedPreferences.getInstance()).getBool(_key) ?? true;
    } catch (_) {
      // A look, nothing more: keep the default.
    }
  }

  static Future<void> toggle() async {
    on.value = !on.value;
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, on.value);
    } catch (_) {}
  }
}

/// Colours for cards over the mountains: smoked glass and white ink, the same
/// day and night so the numbers read the same over any sky.
const scenePalette = Palette(
  bg: Color(0xFF16222F),
  surface: Color(0xFF1D2A38),
  surface2: Color(0x33FFFFFF),
  border: Color(0x33FFFFFF),
  text: Color(0xFFFFFFFF),
  muted: Color(0xFFDCE5EE),
  faint: Color(0xFFB9C7D6),
  accent: Color(0xFFFFFFFF),
  accentSoft: Color(0x26FFFFFF),
  onAccent: Color(0xFF14202C),
  accent2: Color(0xFFFFB877),
  glass: Color(0xA6152230),
  glassBorder: Color(0x29FFFFFF),
  glow1: Color(0x00FFFFFF),
  glow2: Color(0x00FFFFFF),
  glow3: Color(0x00FFFFFF),
  good: Color(0xFF8FE8B8),
  warn: Color(0xFFFFD08A),
  bad: Color(0xFFFFB3AB),
  navFill: Color(0xCC152230),
  shadow: Color(0x33000000),
);

ThemeData sceneTheme() {
  final base = buildTheme(Brightness.dark);
  const p = scenePalette;
  return base.copyWith(
    extensions: const [scenePalette],
    colorScheme: base.colorScheme.copyWith(primary: p.accent, onPrimary: p.onAccent, onSurface: p.text, onSurfaceVariant: p.muted, error: p.bad),
    appBarTheme: base.appBarTheme.copyWith(backgroundColor: Colors.transparent, foregroundColor: p.text),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(foregroundColor: p.text, backgroundColor: p.glass, minimumSize: const Size(0, 46), side: const BorderSide(color: Color(0x40FFFFFF)), shape: const StadiumBorder()),
    ),
  );
}

enum SkyTime { dawn, day, dusk, night }

SkyTime skyAt(int hour) => switch (hour) {
      >= 5 && < 8 => SkyTime.dawn,
      >= 8 && < 17 => SkyTime.day,
      >= 17 && < 20 => SkyTime.dusk,
      _ => SkyTime.night,
    };

/// A drawn mountain valley whose light follows the clock. Painted once and
/// kept, so what's on top of it scrolls and animates freely.
class MountainScene extends StatelessWidget {
  const MountainScene({super.key, required this.time, required this.child});
  final SkyTime time;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        ExcludeSemantics(child: RepaintBoundary(child: CustomPaint(painter: MountainPainter(time), isComplex: true))),
        RepaintBoundary(child: child),
      ]);
}

class _Light {
  const _Light(this.sky, this.haze, this.far, this.mid, this.near, this.ground, this.snowLit, this.snowShade, this.orb);
  final List<Color> sky;
  final Color haze, far, mid, near, ground, snowLit, snowShade, orb;
}

const _lights = {
  SkyTime.dawn: _Light([Color(0xFF2C3B5E), Color(0xFF6F6A90), Color(0xFFE0A08C), Color(0xFFF6CFA6)], Color(0xFFF2C3A2), Color(0xFF7B7596), Color(0xFF50577A), Color(0xFF333E58), Color(0xFF1C2838),
      Color(0xFFFFD9C2), Color(0xFFA796B4), Color(0xFFFFE6C2)),
  SkyTime.day: _Light([Color(0xFF24486F), Color(0xFF3F6D99), Color(0xFF7FA8C9), Color(0xFFC4D9E6)], Color(0xFFC9DCE8), Color(0xFF6D8AA5), Color(0xFF48687F), Color(0xFF3B5A52), Color(0xFF22392F),
      Color(0xFFF7FBFF), Color(0xFFA9C0D6), Color(0xFFFFFBEA)),
  SkyTime.dusk: _Light([Color(0xFF231F45), Color(0xFF59396B), Color(0xFFC4626B), Color(0xFFF5A66B)], Color(0xFFE39070), Color(0xFF74506F), Color(0xFF4A3B5E), Color(0xFF2E2C48), Color(0xFF191C2E),
      Color(0xFFFFC09B), Color(0xFF93698A), Color(0xFFFFD29A)),
  SkyTime.night: _Light([Color(0xFF070D1C), Color(0xFF101C35), Color(0xFF1E3352), Color(0xFF35506F)], Color(0xFF3B5673), Color(0xFF2B405C), Color(0xFF1E3049), Color(0xFF142235), Color(0xFF0A131F),
      Color(0xFF9DB5D3), Color(0xFF506C8E), Color(0xFFEFF4FF)),
};

class MountainPainter extends CustomPainter {
  const MountainPainter(this.time);
  final SkyTime time;

  /// A jagged ridge from midpoint displacement: the same seed always draws the same mountains.
  static List<double> _ridge(int seed, double rough) {
    final rnd = math.Random(seed);
    var pts = [rnd.nextDouble() * 0.4 + 0.3, rnd.nextDouble() * 0.4 + 0.5, rnd.nextDouble() * 0.4 + 0.2, rnd.nextDouble() * 0.4 + 0.6, rnd.nextDouble() * 0.4 + 0.3];
    var amp = 0.34;
    for (var k = 0; k < 6; k++) {
      final next = <double>[];
      for (var i = 0; i < pts.length - 1; i++) {
        next
          ..add(pts[i])
          ..add((pts[i] + pts[i + 1]) / 2 + (rnd.nextDouble() - 0.5) * amp);
      }
      pts = next..add(pts.last);
      amp *= rough;
    }
    return pts;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final l = _lights[time]!;
    final w = size.width, h = size.height;
    final all = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(all);
    canvas.drawRect(all, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: l.sky, stops: const [0, 0.25, 0.52, 0.68]).createShader(all));

    // Keep the top quiet behind the headline.
    canvas.drawRect(all, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withValues(alpha: 0.24), Colors.black.withValues(alpha: 0)], stops: const [0, 0.35]).createShader(all));

    if (time == SkyTime.night) {
      final rnd = math.Random(7);
      for (var i = 0; i < 170; i++) {
        final o = Offset(rnd.nextDouble() * w, math.pow(rnd.nextDouble(), 1.4) * h * 0.5);
        canvas.drawCircle(o, rnd.nextDouble() * 1.1 + 0.3, Paint()..color = Colors.white.withValues(alpha: 0.25 + rnd.nextDouble() * 0.6));
      }
    }

    // Sun or moon, with its glow. Low at dawn and dusk.
    final phone = w < 700;
    final orb = switch (time) {
      SkyTime.dawn => Offset(w * (phone ? 0.52 : 0.42), h * 0.19),
      SkyTime.day => Offset(w * (phone ? 0.70 : 0.44), h * (phone ? 0.035 : 0.08)),
      SkyTime.dusk => Offset(w * (phone ? 0.94 : 0.74), h * 0.17),
      SkyTime.night => Offset(w * (phone ? 0.93 : 0.74), h * (phone ? 0.10 : 0.07)),
    };
    final r = math.min(w, h) * (time == SkyTime.night ? 0.028 : 0.036);
    final glow = Rect.fromCircle(center: orb, radius: r * 9);
    canvas.drawRect(glow, Paint()..shader = RadialGradient(colors: [l.orb.withValues(alpha: time == SkyTime.night ? 0.22 : 0.5), l.orb.withValues(alpha: 0)]).createShader(glow));
    canvas.drawCircle(orb, r, Paint()..color = l.orb);

    // The high peaks, back to front, then two nearer ranges fading into haze at their feet.
    // Placed from the middle in screen heights, so the summit clears the headline at any width.
    final cx = w / 2;
    for (final (i, (dx, top, half)) in const [(-0.98, 0.26, 0.40), (0.72, 0.20, 0.44), (-0.42, 0.24, 0.42), (1.02, 0.27, 0.36), (0.14, 0.085, 0.50), (-0.70, 0.36, 0.36), (0.52, 0.33, 0.34)].indexed) {
      _peak(canvas, Offset(cx + dx * h, h * top), h * half, h * 0.68, 40 + i, l);
    }
    _range(canvas, size, _ridge(5, 0.50), top: 0.50, depth: 0.20, color: l.mid, haze: l.haze);
    _range(canvas, size, _ridge(12, 0.46), top: 0.68, depth: 0.15, color: l.near, haze: Color.lerp(l.haze, l.near, 0.55)!);

    // A dark treeline along the bottom.
    final rnd = math.Random(3);
    final trees = Path();
    final base = h * 0.90;
    double land(double x) => base + math.sin(x / w * 5.1 + 0.6) * h * 0.022;
    trees.moveTo(0, h);
    for (var x = 0.0; x <= w; x += 12) {
      trees.lineTo(x, land(x));
    }
    trees
      ..lineTo(w, land(w))
      ..lineTo(w, h)
      ..close();
    final unit = h * 0.05;
    for (var x = -6.0; x < w + 10; x += unit * (0.16 + rnd.nextDouble() * 0.22)) {
      final th = unit * (0.45 + rnd.nextDouble() * 0.85), tw = th * 0.32, y = land(x) + 4;
      for (var k = 0; k < 3; k++) {
        final t = y - th * (0.28 * k), s = 1 - k * 0.26;
        trees.addPolygon([Offset(x - tw * s, t), Offset(x, t - th * 0.52), Offset(x + tw * s, t)], true);
      }
    }
    canvas.drawPath(trees, Paint()..color = l.ground);
    canvas.restore();
  }

  void _range(Canvas canvas, Size size, List<double> ridge, {required double top, required double depth, required Color color, required Color haze}) {
    final w = size.width, h = size.height, n = ridge.length - 1;
    // Peaks keep their shape on a narrow phone: show part of the range, not a squeezed one.
    final span = math.max(w, h * 1.25);
    final left = (w - span) / 2;
    Offset at(int i) => Offset(left + span * i / n, h * (top + depth * (1 - ridge[i].clamp(0.0, 1.1))));
    final path = Path()..moveTo(at(0).dx, h);
    for (var i = 0; i <= n; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    path
      ..lineTo(at(n).dx, h)
      ..close();
    final box = Rect.fromLTRB(0, h * top, w, h * (top + depth + 0.22));
    canvas.drawPath(path, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color, Color.lerp(color, haze, 0.75)!]).createShader(box));
  }

  /// One peak: rough edges, a lit and a shaded face either side of a wandering
  /// spine, and a snow cap that runs down the gullies.
  void _peak(Canvas canvas, Offset summit, double half, double foot, int seed, _Light l) {
    final rnd = math.Random(seed);
    const n = 26;
    final drop = foot - summit.dy;
    // Steep near the top, spreading out towards the foot.
    double spread(double t) => half * (0.72 * t + 0.28 * t * t);
    List<Offset> edge(double side, double rough) => [
          for (var i = 0; i <= n; i++) Offset(summit.dx + side * spread(i / n) + (i == 0 ? 0 : (rnd.nextDouble() - 0.5) * half * rough), summit.dy + drop * i / n),
        ];
    final left = edge(-1, 0.035), right = edge(1, 0.035);
    var x = 0.0;
    final spine = [
      for (var i = 0; i <= n; i++) Offset(summit.dx + (i == 0 ? 0 : x += (rnd.nextDouble() - 0.44) * half * 0.05), summit.dy + drop * i / n),
    ];
    final box = Rect.fromLTRB(summit.dx - half, summit.dy, summit.dx + half, foot);
    Paint face(Color c) => Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c, Color.lerp(c, l.haze, 0.8)!]).createShader(box);
    final whole = Path()..addPolygon([...left, ...right.reversed], true);
    final shaded = Path()..addPolygon([...spine, ...right.reversed], true);
    canvas
      ..drawPath(whole, face(Color.lerp(l.far, l.snowLit, 0.18)!))
      ..drawPath(shaded, face(Color.lerp(l.far, l.mid, 0.7)!));

    // The snow line: long tongues and short ones, lower on a high peak.
    final line = summit.dy + drop * 0.34;
    final reach = spread(0.62);
    final cap = Path()..moveTo(summit.dx - reach, summit.dy - 4);
    const teeth = 22;
    for (var i = 0; i <= teeth; i++) {
      final d = (i / teeth - 0.5).abs() * 2;
      final y = line - drop * 0.05 * d + (i.isEven ? -1 : 1) * drop * (0.03 + rnd.nextDouble() * 0.075);
      cap.lineTo(summit.dx - reach + 2 * reach * i / teeth + (rnd.nextDouble() - 0.5) * reach * 0.05, y);
    }
    cap
      ..lineTo(summit.dx + reach, summit.dy - 4)
      ..close();
    canvas
      ..save()
      ..clipPath(whole)
      ..drawPath(cap, Paint()..color = l.snowLit.withValues(alpha: 0.94))
      ..clipPath(shaded)
      ..drawPath(cap, Paint()..color = l.snowShade)
      ..restore();
  }

  @override
  bool shouldRepaint(MountainPainter old) => old.time != time;
}
