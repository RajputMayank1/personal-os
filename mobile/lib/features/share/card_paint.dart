import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Hand-drawn share cards, the same look as the website's: gradient
/// background, three soft glows, frosted glass tiles and an ink gradient for
/// rings and bars. Drawn straight onto a canvas so the saved PNG is sharp at
/// full size (1080 wide) and looks the same on every phone.

class ShareTheme {
  const ShareTheme(this.id, this.name, this.dark, this.bg, this.glows, this.ink);
  final String id, name;
  final bool dark;
  final List<Color> bg, glows, ink;

  Color get text => dark ? Colors.white : const Color(0xFF16163A);
  Color get muted => dark ? Colors.white.withValues(alpha: 0.7) : const Color(0xFF16163A).withValues(alpha: 0.64);
}

const shareThemes = [
  ShareTheme('aurora', 'Aurora', true, [Color(0xFF141634), Color(0xFF24185A), Color(0xFF0B2A45)], [Color(0xFF4C6EF5), Color(0xFF9C36B5), Color(0xFF12B886)], [Color(0xFF7C93FF), Color(0xFFD0BFFF)]),
  ShareTheme('sunset', 'Sunset', true, [Color(0xFF2B0F2E), Color(0xFF5C1A3E), Color(0xFF7A2E12)], [Color(0xFFF76707), Color(0xFFE64980), Color(0xFFFAB005)], [Color(0xFFFFD43B), Color(0xFFFF8787)]),
  ShareTheme('forest', 'Forest', true, [Color(0xFF05201C), Color(0xFF0C3A32), Color(0xFF0B2B3A)], [Color(0xFF12B886), Color(0xFF40C057), Color(0xFF15AABF)], [Color(0xFF8CE99A), Color(0xFF63E6BE)]),
  ShareTheme('daylight', 'Daylight', false, [Color(0xFFEEF1FF), Color(0xFFF6ECFF), Color(0xFFE6F6FF)], [Color(0xFF748FFC), Color(0xFFDA77F2), Color(0xFF38D9A9)], [Color(0xFF3B5BDB), Color(0xFF7048E8)]),
];

ShareTheme shareTheme(String id) => shareThemes.firstWhere((t) => t.id == id, orElse: () => shareThemes.first);

/// 12,34,567: numbers grouped the Indian way, as on the website.
String groupIn(num n) {
  final neg = n < 0;
  final s = n.abs().round().toString();
  if (s.length <= 3) return '${neg ? '-' : ''}$s';
  final last = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${neg ? '-' : ''}${parts.join(',')},$last';
}

String formatMinsShort(num m) {
  final r = m.round();
  final h = r ~/ 60, mm = r % 60;
  if (h == 0) return '${mm}m';
  return mm > 0 ? '${h}h ${mm}m' : '${h}h';
}

/// Formats a Wrapped headline number while it counts up.
String fmtValue(num n, String fmt) {
  final r = n.round();
  switch (fmt) {
    case 'mins':
      return formatMinsShort(r);
    case 'pct':
      return '$r%';
    case 'mood':
      return ((n * 10).round() / 10).toStringAsFixed(1);
    case 'sleep':
      final h = r ~/ 60, m = r % 60;
      return m > 0 ? '${h}h ${m}m' : '${h}h';
    default:
      return groupIn(r);
  }
}

// ---------------------------------------------------------------------------
// Drawing helpers.

double _ease(double t) => 1 - math.pow(1 - t.clamp(0.0, 1.0), 3).toDouble();
double _stagger(double t, double i) => _ease((t - i * 0.08) / 0.7);

/// The font cards are drawn in; null uses the app's own.
String? cardFont;

FontWeight _w(int w) => FontWeight.values[(w ~/ 100 - 1).clamp(0, 8)];

TextPainter _tp(String s, double size, int weight, {Color? color, Paint? paint, List<Shadow>? shadows}) {
  return TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(fontFamily: cardFont, fontSize: size, fontWeight: _w(weight), color: paint == null ? color : null, foreground: paint, shadows: shadows, height: 1),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
}

double measure(String s, double size, int weight) => _tp(s, size, weight).width;

/// Draws one line with its baseline at [y], like canvas fillText.
void text(Canvas c, String s, double x, double y, double size, int weight, {Color? color, Paint? paint, TextAlign align = TextAlign.left, double blur = 0, Color? glow}) {
  if (s.isEmpty) return;
  final p = _tp(s, size, weight, color: color, paint: paint, shadows: blur > 0 && glow != null ? [Shadow(color: glow, blurRadius: blur / 2)] : null);
  final base = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  final dx = align == TextAlign.center ? x - p.width / 2 : (align == TextAlign.right ? x - p.width : x);
  p.paint(c, Offset(dx, y - base));
}

/// Shrinks text until it fits [max] wide; returns the size used.
double fitText(String s, int weight, double size, double max) {
  var sz = size;
  while (sz > 12 && measure(s, sz, weight) > max) {
    sz -= 2;
  }
  return sz;
}

List<String> wrapText(String s, double size, int weight, double max) {
  final lines = <String>[];
  var cur = '';
  for (final w in s.split(RegExp(r'\s+'))) {
    final next = cur.isEmpty ? w : '$cur $w';
    if (measure(next, size, weight) > max && cur.isNotEmpty) {
      lines.add(cur);
      cur = w;
    } else {
      cur = next;
    }
  }
  if (cur.isNotEmpty) lines.add(cur);
  return lines;
}

Paint inkPaint(ShareTheme t, Offset a, Offset b) => Paint()..shader = ui.Gradient.linear(a, b, t.ink);

RRect _rr(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(math.max(0, math.min(r, math.min(w / 2, h / 2)))));

void _fade(Canvas c, double a, void Function() draw) {
  if (a >= 0.999) return draw();
  if (a <= 0.001) return;
  c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, a));
  draw();
  c.restore();
}

void glass(Canvas c, ShareTheme t, double x, double y, double w, double h, double r) {
  final rr = _rr(x, y, w, h, r);
  c.drawRRect(rr, Paint()..color = t.dark ? Colors.white.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.62));
  c.drawRRect(
    rr,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = t.dark ? Colors.white.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.95),
  );
  if (!t.dark) {
    c.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color.fromRGBO(40, 40, 90, 0.08),
    );
  }
}

void paintBackground(Canvas c, ShareTheme t, double w, double h) {
  final rect = Rect.fromLTWH(0, 0, w, h);
  c.drawRect(rect, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), t.bg, const [0, 0.55, 1]));
  void glow(double cx, double cy, double r, Color col, double a) {
    c.drawRect(rect, Paint()..shader = ui.Gradient.radial(Offset(cx, cy), r, [col.withValues(alpha: a), col.withValues(alpha: 0)]));
  }

  final ga = t.dark ? 0.55 : 0.45;
  glow(w * 0.05, h * 0.08, w * 0.85, t.glows[0], ga);
  glow(w * 1.0, h * 0.42, w * 0.8, t.glows[1], ga * 0.85);
  glow(w * 0.2, h * 1.0, w * 0.9, t.glows[2], ga * 0.7);
}

/// "Made with SelfStacker" with the gradient dot, centred on [footY].
void drawBrand(Canvas c, ShareTheme t, double w, double footY) {
  const brand = 'Made with SelfStacker';
  final lw = measure(brand, 28, 600);
  const dot = 16.0;
  final bx = (w - lw - dot - 14) / 2;
  c.drawCircle(Offset(bx + dot / 2, footY - 9), dot / 2, inkPaint(t, Offset(bx, 0), Offset(bx + dot, 0)));
  text(c, brand, bx + dot + 14, footY, 28, 600, color: t.dark ? Colors.white.withValues(alpha: 0.68) : const Color(0xFF16163A).withValues(alpha: 0.62));
}

void _pill(Canvas c, ShareTheme t, String label, double x, double y, {bool center = false}) {
  final pw = measure(label, 26, 700) + 44;
  final px = center ? x - pw / 2 : x;
  c.drawRRect(_rr(px, y - 34, pw, 50, 25), Paint()..color = t.dark ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.75));
  text(c, label, px + 22, y, 26, 700, color: t.text);
}

/// A ring: faint track, then the ink arc from the top with a soft glow.
void _ring(Canvas c, ShareTheme t, Offset center, double r, double lw, double value, double glowBlur) {
  final rect = Rect.fromCircle(center: center, radius: r);
  c.drawCircle(
    center,
    r,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = lw
      ..color = t.dark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFF16163A).withValues(alpha: 0.08),
  );
  final v = value.clamp(0.001, 1.0);
  final sweep = v * math.pi * 2;
  c.drawArc(
    rect,
    -math.pi / 2,
    sweep,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = lw
      ..strokeCap = StrokeCap.round
      ..color = t.ink[1].withValues(alpha: t.dark ? 0.55 : 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowBlur / 2),
  );
  c.drawArc(
    rect,
    -math.pi / 2,
    sweep,
    false,
    inkPaint(t, Offset(center.dx - r, center.dy - r), Offset(center.dx + r, center.dy + r))
      ..style = PaintingStyle.stroke
      ..strokeWidth = lw
      ..strokeCap = StrokeCap.round,
  );
}

/// Value over label, centred as a block in a glass tile.
void _tile(Canvas c, ShareTheme t, String value, String label, double x, double y, double w, double h, {required double r, required double pad, required double vMax, required double lMax, required double gapV}) {
  glass(c, t, x, y, w, h, r);
  final vs = fitText(value, 800, vMax, w - pad * 2);
  final ls = fitText(label, 500, lMax, w - pad * 2);
  final block = vs * 0.74 + gapV + ls * 0.74;
  final top = y + (h - block) / 2;
  text(c, value, x + pad, top + vs * 0.74, vs, 800, color: t.text);
  text(c, label, x + pad, top + block, ls, 500, color: t.muted);
}

/// Renders a picture to PNG bytes.
Future<Uint8List> renderPng(int w, int h, void Function(Canvas c) paint) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  paint(c);
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

/// Shows a 1080-wide card scaled down to fit, painted live.
class CardCanvas extends StatelessWidget {
  const CardCanvas({super.key, required this.width, required this.height, required this.paint});
  final double width, height;
  final void Function(Canvas c) paint;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: width / height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: CustomPaint(painter: _ScaledPainter(width, height, paint), size: Size.infinite),
      ),
    );
  }
}

class _ScaledPainter extends CustomPainter {
  _ScaledPainter(this.w, this.h, this.draw);
  final double w, h;
  final void Function(Canvas c) draw;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / w, size.height / h);
    draw(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScaledPainter old) => true;
}

// ---------------------------------------------------------------------------
// The monthly share card.

class CardFormat {
  const CardFormat(this.id, this.w, this.h, this.label, this.hint);
  final String id, label, hint;
  final double w, h;
}

const cardFormats = [
  CardFormat('story', 1080, 1920, 'Story', '9:16 for Instagram, WhatsApp status'),
  CardFormat('portrait', 1080, 1350, 'Post', '4:5 for an Instagram post'),
  CardFormat('square', 1080, 1080, 'Square', '1:1 for anywhere'),
];

class ShareMetric {
  const ShareMetric(this.id, this.value, this.label, this.private);
  factory ShareMetric.fromJson(Map<String, dynamic> j) => ShareMetric('${j['id']}', '${j['value']}', '${j['label']}', j['private'] == true);
  final String id, value, label;
  final bool private;
}

class ShareDay {
  const ShareDay(this.date, this.habits, this.checkin, this.future);
  factory ShareDay.fromJson(Map<String, dynamic> j) => ShareDay('${j['date']}', (j['habits'] as num?)?.toDouble(), j['checkin'] == true, j['future'] == true);
  final String date;
  final double? habits;
  final bool checkin, future;

  /// How strongly to colour the day, 0-1, or null for a day still to come.
  double? get strength => future ? null : (habits ?? (checkin ? 0.6 : 0));
}

typedef Hero = ({String id, double value, String text, String label});

/// The ring at the top: habits kept if picked, else days checked in.
Hero? heroOf(Map<String, dynamic> x, List<String> selected) {
  final rate = x['habitRate'] as num?;
  final checkins = (x['checkins'] as num?)?.toInt() ?? 0;
  final soFar = (x['daysSoFar'] as num?)?.toInt() ?? 1;
  if (rate != null && selected.contains('habits')) return (id: 'habits', value: rate / 100, text: '$rate%', label: 'habits kept');
  if (checkins > 0 && selected.contains('checkins')) {
    return (id: 'checkins', value: math.min(1, checkins / math.max(1, soFar)).toDouble(), text: '$checkins', label: 'of $soFar days checked in');
  }
  return null;
}

void paintShareCard(Canvas c, CardFormat f, ShareTheme t, {required String title, required String subtitle, String? name, Hero? hero, required List<ShareMetric> metrics, List<ShareDay>? days}) {
  final w = f.w, h = f.h;
  final p = f.id == 'square' ? 72.0 : 84.0;
  final story = f.id == 'story';
  paintBackground(c, t, w, h);

  var y = story ? 150.0 : p + 8;
  _pill(c, t, subtitle.toUpperCase(), p, y);
  y += story ? 118 : 96;
  final ts = fitText(title, 800, story ? 104 : 84, w - p * 2);
  text(c, title, p, y, ts, 800, color: t.text);
  if (name != null) {
    y += ts * 0.62;
    text(c, name, p, y, story ? 38 : 32, 500, color: t.muted);
  }

  const footH = 70.0;
  final footY = h - (story ? 120 : p);
  drawBrand(c, t, w, footY);

  final stripH = days != null ? (story ? 150.0 : 118.0) : 0.0;
  final stripY = footY - footH - stripH + 10;
  if (days != null && days.isNotEmpty) {
    text(c, 'EVERY DAY', p, stripY, 26, 600, color: t.muted);
    final n = days.length;
    final gap = n > 20 ? 6.0 : 10.0;
    final cell = (w - p * 2 - gap * (n - 1)) / n;
    final ch = story ? 74.0 : 56.0;
    final top = stripY + 26;
    for (var i = 0; i < n; i++) {
      final x = p + i * (cell + gap);
      final s = days[i].strength;
      final rr = _rr(x, top, cell, ch, math.min(10, cell / 2.2));
      if (s == null) {
        c.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = t.dark ? Colors.white.withValues(alpha: 0.16) : const Color(0xFF16163A).withValues(alpha: 0.12),
        );
      } else if (s <= 0) {
        c.drawRRect(rr, Paint()..color = t.dark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFF16163A).withValues(alpha: 0.08));
      } else {
        _fade(c, 0.3 + 0.7 * s, () => c.drawRRect(rr, inkPaint(t, Offset(0, top + ch), Offset(0, top))));
      }
    }
  }

  final midTop = y + (story ? 90 : 60);
  final midBottom = days != null ? stripY - 56 : footY - footH - 20;
  var gridTop = midTop;
  if (hero != null) {
    final r = story ? 190.0 : (f.id == 'portrait' ? 120.0 : 96.0);
    final lw = story ? 34.0 : 24.0;
    final cx = story ? w / 2 : p + r + lw / 2;
    final cy = midTop + r + lw / 2;
    _ring(c, t, Offset(cx, cy), r, lw, hero.value, 36);
    final hs = fitText(hero.text, 800, story ? 120 : 76, r * 1.5);
    text(c, hero.text, cx, cy + hs * 0.2 + (story ? 0 : hs * 0.15), hs, 800, color: t.text, align: TextAlign.center);
    if (story) {
      text(c, hero.label, cx, cy + hs * 0.2 + 56, 34, 500, color: t.muted, align: TextAlign.center);
      gridTop = cy + r + lw / 2 + 64;
    } else {
      final lx = cx + r + lw + 36;
      final ls = fitText(hero.label, 700, 46, w - p - lx);
      text(c, hero.label, lx, cy + 14, ls, 700, color: t.text);
      gridTop = cy + r + lw / 2 + 40;
    }
  }

  final items = metrics.where((m) => m.id != hero?.id).toList();
  if (items.isEmpty) return;
  final cols = story ? 2 : 3;
  final rows = (items.length / cols).ceil();
  final gap = story ? 24.0 : 18.0;
  final avail = math.max(120.0, midBottom - gridTop);
  final th = math.min(story ? 210.0 : 190.0, (avail - gap * (rows - 1)) / rows);
  final tw = (w - p * 2 - gap * (cols - 1)) / cols;
  for (var i = 0; i < items.length; i++) {
    final r = i ~/ cols;
    final inRow = math.min(cols, items.length - r * cols);
    final col = i % cols;
    final ww = inRow < cols ? (w - p * 2 - gap * (inRow - 1)) / inRow : tw;
    final x = p + col * (ww + gap);
    final yy = gridTop + r * (th + gap);
    _tile(c, t, items[i].value, items[i].label, x, yy, ww, th, r: 32, pad: 30, vMax: math.min(story ? 76 : 64, th * (story ? 0.4 : 0.37)), lMax: math.min(30, th * 0.17), gapV: math.max(18, th * 0.15));
  }
}

// ---------------------------------------------------------------------------
// Year Wrapped story cards (1080×1920).

const wrappedW = 1080.0, wrappedH = 1920.0;
const _p = 84.0;
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

class Slide {
  Slide.fromJson(Map<String, dynamic> j)
    : id = '${j['id']}',
      private = j['private'] == true,
      kicker = '${j['kicker'] ?? ''}',
      title = j['title'] as String?,
      layout = '${j['layout'] ?? 'stat'}',
      hero = j['hero'] is Map ? (n: ((j['hero'] as Map)['n'] as num).toDouble(), fmt: '${(j['hero'] as Map)['fmt']}', label: '${(j['hero'] as Map)['label']}', ring: ((j['hero'] as Map)['ring'] as num?)?.toDouble()) : null,
      lines = [for (final l in (j['lines'] as List? ?? const [])) '$l'],
      tiles = [for (final m in (j['tiles'] as List? ?? const [])) (value: '${(m as Map)['value']}', label: '${m['label']}')],
      bars = j['bars'] is Map
          ? (
              values: [for (final v in ((j['bars'] as Map)['values'] as List)) (v as num?)?.toDouble()],
              labels: [for (final l in ((j['bars'] as Map)['labels'] as List)) '$l'],
              caption: '${(j['bars'] as Map)['caption'] ?? ''}',
            )
          : null,
      list = [for (final m in (j['list'] as List? ?? const [])) (emoji: (m as Map)['emoji'] as String?, name: '${m['name']}', value: '${m['value'] ?? ''}')],
      pixels = j['pixels'] is List
          ? [
              for (final row in j['pixels'] as List) [for (final v in row as List) (v as num?)?.toDouble()],
            ]
          : null;

  final String id, kicker, layout;
  final bool private;
  final String? title;
  final ({double n, String fmt, String label, double? ring})? hero;
  final List<String> lines;
  final List<({String value, String label})> tiles;
  final ({List<double?> values, List<String> labels, String caption})? bars;
  final List<({String? emoji, String name, String value})> list;
  final List<List<double?>>? pixels;
}

class _W {
  _W(this.c, this.t, this.year, this.name, this.at);
  final Canvas c;
  final ShareTheme t;
  final int year;
  final String? name;
  final double at;
}

/// Draws one Wrapped card; [at] (0-1) animates it in. Saved images use 1.
/// [brand] false leaves the "Made with SelfStacker" mark off (Pro).
void paintSlide(Canvas c, Slide s, ShareTheme t, {required int year, String? name, double at = 1, bool brand = true}) {
  paintBackground(c, t, wrappedW, wrappedH);
  final w = _W(c, t, year, name, at);
  switch (s.layout) {
    case 'intro':
      _intro(w, s);
    case 'persona':
      _persona(w, s);
    case 'pixels':
      _pixels(w, s);
    case 'summary':
      _summary(w, s);
    default:
      _stat(w, s);
  }
  if (brand) drawBrand(c, t, wrappedW, wrappedH - 110);
}

void _rings(_W w, double cx, double cy, double r0, int n) {
  for (var i = 0; i < n; i++) {
    final r = r0 + i * 70;
    final a = -math.pi / 2 + i * 0.9 + w.at * (0.6 + i * 0.2);
    w.c.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      a,
      math.pi * (0.9 + 0.35 * i) * _ease(w.at),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 10 - i * 1.5
        ..color = (i.isOdd ? w.t.ink[1] : w.t.ink[0]).withValues(alpha: ((w.t.dark ? 0.35 : 0.3) - i * 0.06).clamp(0, 1)),
    );
  }
}

void _sparkle(Canvas c, double x, double y, double r, Color col) {
  final path = Path()
    ..moveTo(x, y - r)
    ..quadraticBezierTo(x, y, x + r, y)
    ..quadraticBezierTo(x, y, x, y + r)
    ..quadraticBezierTo(x, y, x - r, y)
    ..quadraticBezierTo(x, y, x, y - r);
  c.drawPath(path, Paint()..color = col);
}

void _intro(_W w, Slide s) {
  final c = w.c, t = w.t;
  _pill(c, t, 'YEAR IN REVIEW', wrappedW / 2, 170, center: true);
  const cy = 820.0;
  _rings(w, wrappedW / 2, cy, 330, 4);
  final a = _ease(w.at);
  _fade(c, a, () {
    text(
      c,
      '${w.year}',
      wrappedW / 2,
      cy + 40 + (1 - a) * 60,
      330,
      900,
      paint: inkPaint(t, const Offset(wrappedW / 2 - 360, cy - 250), const Offset(wrappedW / 2 + 360, cy + 50)),
      align: TextAlign.center,
      blur: 50,
      glow: t.ink[1].withValues(alpha: t.dark ? 0.5 : 0.25),
    );
    text(c, s.title ?? 'Wrapped', wrappedW / 2, cy + 230, 150, 800, color: t.text, align: TextAlign.center);
    if (s.kicker.toLowerCase().contains('so far')) text(c, 'SO FAR', wrappedW / 2, cy + 300, 40, 600, color: t.muted, align: TextAlign.center);
  });
  _fade(c, _stagger(w.at, 3), () {
    var y = 1390.0;
    for (var i = 0; i < s.lines.length; i++) {
      final size = i == 0 ? 48.0 : 36.0;
      final weight = i == 0 ? 700 : 500;
      for (final l in wrapText(s.lines[i], size, weight, wrappedW - _p * 2)) {
        text(c, l, wrappedW / 2, y, size, weight, color: i == 0 ? t.text : t.muted, align: TextAlign.center);
        y += i == 0 ? 62 : 50;
      }
      y += 18;
    }
  });
  if (w.name != null) text(c, w.name!, wrappedW / 2, 330, 36, 600, color: t.muted, align: TextAlign.center);
  _sparkle(c, 190, 520, 26, t.ink[1].withValues(alpha: 0.8));
  _sparkle(c, 900, 1180, 34, t.ink[0].withValues(alpha: 0.8));
  _sparkle(c, 860, 430, 16, t.ink[0].withValues(alpha: 0.7));
}

double _header(_W w, Slide s) {
  final c = w.c, t = w.t;
  _pill(c, t, '${w.year} WRAPPED', _p, 170);
  var y = 320.0;
  for (final l in wrapText(s.kicker, 84, 800, wrappedW - _p * 2)) {
    text(c, l, _p, y, 84, 800, color: t.text);
    y += 96;
  }
  if (s.title != null && s.layout == 'stat') {
    for (final l in wrapText(s.title!, 40, 500, wrappedW - _p * 2)) {
      text(c, l, _p, y - 20, 40, 500, color: t.muted);
      y += 52;
    }
  }
  return y;
}

void _stat(_W w, Slide s) {
  final c = w.c, t = w.t;
  final top = _header(w, s) + 10;
  const bottom = wrappedH - 210;
  const gap = 50.0;
  double ringH(double k) => 2 * 190 * k + 34 + 90;
  double bigH(double k) => 230 * k + 70;
  double heroH(double k) => s.hero == null ? 0 : (s.hero!.ring != null ? ringH(k) : bigH(k));
  final lineCount = s.lines.length;
  final linesH = lineCount * 52.0;
  double listH(double k) => s.list.isEmpty ? 0 : s.list.length * 100 * k + (s.list.length - 1) * 14;
  final tileRows = (s.tiles.length / 2).ceil();
  double tilesH(double k) => tileRows == 0 ? 0 : tileRows * 168 * k + (tileRows - 1) * 22;
  double barsH(double k) => s.bars == null ? 0 : 290 * k;
  final blocks = [s.hero != null, lineCount > 0, s.list.isNotEmpty, tileRows > 0, s.bars != null].where((b) => b).length;
  double total(double k) => heroH(k) + linesH + listH(k) + tilesH(k) + barsH(k) + gap * math.max(0, blocks - 1);
  var k = 1.0;
  while (k > 0.55 && total(k) > bottom - top) {
    k -= 0.03;
  }
  var y = top + math.max(0, (bottom - top - total(k)) / 3);
  var step = 0.0;

  final h = s.hero;
  if (h != null) {
    final a = _stagger(w.at, step++);
    final shown = fmtValue(h.n * a, h.fmt);
    if (h.ring != null) {
      final r = 190 * k;
      const lw = 34.0;
      const cx = wrappedW / 2;
      final cy = y + r + lw / 2;
      _ring(c, t, Offset(cx, cy), r, lw, h.ring! * a, 40);
      final hs = fitText(shown, 800, 124 * k, r * 1.5);
      text(c, shown, cx, cy + hs * 0.33, hs, 800, color: t.text, align: TextAlign.center);
      text(c, h.label, cx, cy + r + lw / 2 + 70, 38, 500, color: t.muted, align: TextAlign.center);
      y += ringH(k);
    } else {
      final size = fitText(fmtValue(h.n, h.fmt), 900, 230 * k, wrappedW - _p * 2);
      text(c, shown, _p - 6, y + size * 0.8, size, 900, paint: inkPaint(t, Offset(_p, y), Offset(_p + 700, y + size)), blur: 40, glow: t.ink[1].withValues(alpha: t.dark ? 0.45 : 0.2));
      text(c, h.label, _p, y + size * 0.8 + 78, 44, 600, color: t.text);
      y += bigH(k);
    }
    y += gap;
  }

  if (lineCount > 0) {
    final yy = y;
    _fade(c, _stagger(w.at, step++), () {
      var ly = yy;
      for (final line in s.lines) {
        final fs = fitText(line, 500, 38, wrappedW - _p * 2);
        text(c, line, _p, ly + 36, fs, 500, color: t.muted);
        ly += 52;
      }
    });
    y += linesH + gap;
  }

  if (s.list.isNotEmpty) {
    final rh = 100 * k;
    for (var i = 0; i < s.list.length; i++) {
      final it = s.list[i];
      final a = _stagger(w.at, step + i * 0.6);
      final x = _p + (1 - a) * 60;
      final ry = y + i * (rh + 14);
      _fade(c, a, () {
        glass(c, t, x, ry, wrappedW - _p * 2, rh, 28);
        final bc = Offset(x + 24 + rh * 0.31, ry + rh / 2);
        c.drawCircle(bc, rh * 0.31, inkPaint(t, Offset(x + 24, ry), Offset(x + 24 + rh * 0.62, ry + rh)));
        text(c, it.emoji ?? '${i + 1}', bc.dx, bc.dy + rh * 0.11, rh * 0.32, 800, color: Colors.white, align: TextAlign.center);
        final nameX = x + 24 + rh * 0.62 + 26;
        var valueW = 0.0;
        if (it.value.isNotEmpty) {
          final vs = 36 * math.max<double>(0.8, k);
          valueW = measure(it.value, vs, 700);
          text(c, it.value, x + wrappedW - _p * 2 - 30, ry + rh / 2 + 13, vs, 700, color: t.text, align: TextAlign.right);
        }
        final max = wrappedW - _p - 30 - valueW - 24 - nameX;
        final ns = fitText(it.name, 600, 38 * math.max<double>(0.8, k), max);
        var name = it.name;
        while (measure(name, ns, 600) > max && name.length > 3) {
          name = '${name.substring(0, name.length - 2)}…';
        }
        text(c, name, nameX, ry + rh / 2 + ns * 0.35, ns, 600, color: t.text);
      });
    }
    step += s.list.length * 0.6;
    y += listH(k) + gap;
  }

  if (tileRows > 0) {
    final th = 168 * k;
    const g = 22.0;
    for (var i = 0; i < s.tiles.length; i++) {
      final r = i ~/ 2;
      final inRow = math.min(2, s.tiles.length - r * 2);
      final tw = (wrappedW - _p * 2 - g * (inRow - 1)) / inRow;
      final x = _p + (i % 2) * (tw + g);
      final a = _stagger(w.at, step + i * 0.4);
      final ty = y + r * (th + g) + (1 - a) * 30;
      _fade(c, a, () => _tile(c, t, s.tiles[i].value, s.tiles[i].label, x, ty, tw, th, r: 30, pad: 30, vMax: math.min(64, th * 0.38), lMax: math.min(30, th * 0.18), gapV: 18));
    }
    step += s.tiles.length * 0.4;
    y += tilesH(k) + gap;
  }

  if (s.bars != null) _bars(w, s.bars!, y, barsH(k), _stagger(w.at, step));
}

void _bars(_W w, ({List<double?> values, List<String> labels, String caption}) b, double y, double h, double a) {
  final c = w.c, t = w.t;
  text(c, b.caption.toUpperCase(), _p, y + 26, 26, 600, color: t.muted);
  final vals = b.values;
  final max = math.max(0.0001, vals.fold<double>(0, (m, v) => math.max(m, v ?? 0)));
  final pos = vals.whereType<double>().where((v) => v > 0);
  final min = pos.isEmpty ? 0.0 : pos.reduce(math.min);
  final floor = min / max > 0.6 ? min * 0.7 : 0.0;
  final n = vals.length;
  const gap = 14.0;
  final bw = (wrappedW - _p * 2 - gap * (n - 1)) / n;
  final top = y + 56;
  final bh = h - 56 - 44;
  var best = -1;
  for (var i = 0; i < n; i++) {
    if (vals[i] != null && (best < 0 || vals[i]! > (vals[best] ?? 0))) best = i;
  }
  for (var i = 0; i < n; i++) {
    final v = vals[i];
    final x = _p + i * (bw + gap);
    final full = v != null && v != 0 ? math.max(10.0, ((v - floor) / (max - floor)) * bh) : 8.0;
    final hh = full * a;
    final rr = _rr(x, top + bh - hh, bw, hh, math.min(12, bw / 2));
    if (v != null && v != 0) {
      if (i == best) {
        c.drawRRect(
          rr,
          Paint()
            ..color = t.ink[1].withValues(alpha: 0.6)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
        );
      }
      _fade(c, i == best ? 1 : 0.45, () => c.drawRRect(rr, inkPaint(t, Offset(0, top + bh), Offset(0, top))));
    } else {
      c.drawRRect(rr, Paint()..color = t.dark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFF16163A).withValues(alpha: 0.08));
    }
    final lab = i < b.labels.length && b.labels[i].isNotEmpty ? b.labels[i].substring(0, 1) : '';
    text(c, lab, x + bw / 2, top + bh + 38, 24, i == best ? 800 : 500, color: i == best ? t.text : t.muted, align: TextAlign.center);
  }
}

void _pixels(_W w, Slide s) {
  final c = w.c, t = w.t;
  var y = _header(w, s);
  text(c, s.title ?? '', _p, y - 6, 46, 600, paint: inkPaint(t, Offset(_p, y), Offset(_p + 600, y + 40)));
  y += 70;
  final grid = s.pixels ?? const [];
  const labelW = 54.0, g = 5.0;
  const cell = (wrappedW - _p * 2 - labelW - g * 30) / 31;
  const rowH = cell + 22;
  final total = grid.fold<int>(0, (n, r) => n + r.length);
  var idx = 0;
  final empty = Paint()..color = t.dark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFF16163A).withValues(alpha: 0.07);
  for (var m = 0; m < grid.length; m++) {
    final ry = y + m * rowH;
    text(c, _months[m % 12].substring(0, 1), _p + 6, ry + cell * 0.78, 26, 600, color: t.muted);
    for (var d = 0; d < grid[m].length; d++) {
      idx++;
      final v = grid[m][d];
      final x = _p + labelW + d * (cell + g);
      final shown = idx / math.max(1, total) <= _ease(w.at) * 1.02;
      final rr = _rr(x, ry, cell, cell, math.min(7, cell / 3));
      if (v == null) {
        c.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = t.dark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFF16163A).withValues(alpha: 0.1),
        );
      } else if (v <= 0 || !shown) {
        c.drawRRect(rr, empty);
      } else {
        _fade(c, 0.28 + 0.72 * v.clamp(0.0, 1.0), () => c.drawRRect(rr, inkPaint(t, Offset(x, ry + cell), Offset(x + cell, ry))));
      }
    }
  }
  y += grid.length * rowH + 40;
  text(c, 'Less', _p, y + 24, 28, 500, color: t.muted);
  const lx = _p + 90;
  for (var i = 0; i < 5; i++) {
    final v = i / 4;
    final rr = _rr(lx + i * 44, y, 32, 32, 8);
    if (v == 0) {
      c.drawRRect(rr, empty);
    } else {
      final yy = y;
      _fade(c, 0.28 + 0.72 * v, () => c.drawRRect(rr, inkPaint(t, Offset(lx, yy + 32), Offset(lx + 32, yy))));
    }
  }
  text(c, 'More', lx + 5 * 44 + 10, y + 24, 28, 500, color: t.muted);
  y += 90;
  for (final line in s.lines) {
    final fs = fitText(line, 500, 36, wrappedW - _p * 2);
    text(c, line, _p, y, fs, 500, color: t.muted);
    y += 50;
  }
}

void _persona(_W w, Slide s) {
  final c = w.c, t = w.t;
  _pill(c, t, '${w.year} WRAPPED', wrappedW / 2, 170, center: true);
  const cy = 860.0;
  _rings(w, wrappedW / 2, cy, 300, 3);
  final a = _ease(w.at);
  text(c, s.kicker.toUpperCase(), wrappedW / 2, cy - 150, 40, 600, color: t.muted, align: TextAlign.center);
  final lines = wrapText(s.title ?? '', 120, 900, wrappedW - _p * 2 - 40);
  const lh = 128.0;
  _fade(c, a, () {
    var y = cy - ((lines.length - 1) * lh) / 2 + 40 + (1 - a) * 40;
    for (final l in lines) {
      final fs = fitText(l, 900, 120, wrappedW - _p * 2);
      text(c, l, wrappedW / 2, y, fs, 900, paint: inkPaint(t, const Offset(_p, cy - 200), const Offset(wrappedW - _p, cy + 200)), align: TextAlign.center, blur: 50, glow: t.ink[1].withValues(alpha: t.dark ? 0.55 : 0.25));
      y += lh;
    }
  });
  _fade(c, _stagger(w.at, 3), () {
    var ly = cy + 380;
    for (final line in s.lines) {
      for (final l in wrapText(line, 40, 500, wrappedW - _p * 2 - 60)) {
        text(c, l, wrappedW / 2, ly, 40, 500, color: t.text, align: TextAlign.center);
        ly += 56;
      }
    }
  });
  _sparkle(c, 210, cy - 360, 30, t.ink[0].withValues(alpha: 0.85));
  _sparkle(c, 880, cy + 260, 40, t.ink[1].withValues(alpha: 0.85));
  _sparkle(c, 150, cy + 200, 18, t.ink[1].withValues(alpha: 0.7));
}

void _summary(_W w, Slide s) {
  final c = w.c, t = w.t;
  _pill(c, t, s.kicker.toUpperCase(), _p, 170);
  var y = 330.0;
  text(c, '${w.year}', _p - 8, y + 20, 200, 900, paint: inkPaint(t, Offset(_p, y - 170), Offset(_p + 640, y)), blur: 40, glow: t.ink[1].withValues(alpha: t.dark ? 0.5 : 0.25));
  y += 110;
  final ts = fitText(s.title ?? '', 800, 64, wrappedW - _p * 2);
  text(c, s.title ?? '', _p, y, ts, 800, color: t.text);
  y += ts * 0.4;
  if (w.name != null) {
    y += 40;
    text(c, w.name!, _p, y, 38, 500, color: t.muted);
  }
  y += 70;
  final tiles = s.tiles;
  if (tiles.isEmpty) return;
  final rows = (tiles.length / 2).ceil();
  const g = 24.0;
  final th = math.min(260.0, (wrappedH - 260 - y - g * (rows - 1)) / rows);
  for (var i = 0; i < tiles.length; i++) {
    final r = i ~/ 2;
    final inRow = math.min(2, tiles.length - r * 2);
    final tw = (wrappedW - _p * 2 - g * (inRow - 1)) / inRow;
    final x = _p + (i % 2) * (tw + g);
    final ty = y + r * (th + g);
    _fade(c, _stagger(w.at, i * 0.5), () => _tile(c, t, tiles[i].value, tiles[i].label, x, ty, tw, th, r: 34, pad: 34, vMax: math.min(80, th * 0.36), lMax: math.min(32, th * 0.16), gapV: 22));
  }
}
