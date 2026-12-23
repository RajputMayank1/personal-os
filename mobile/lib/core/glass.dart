import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// The soft coloured glows behind every page, like the web app's body background.
class Aurora extends StatelessWidget {
  const Aurora({super.key, required this.child, this.maxWidth = 860});
  final Widget child;

  /// Pages keep a readable measure on tablets and desktops; the backdrop still fills the screen.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget glow(Color c, Alignment a, double size) => Align(
          alignment: a,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)])),
          ),
        );
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: p.bg,
      child: Stack(children: [
        // The canvas is brushed metal: silver by day, graphite at night: soft light and shade
        // running across, with a fine vertical grain.
        Positioned.fill(child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _BrushedMetal(dark))))),
        // Two layers: the glows are painted once and kept, so scrolling the
        // page on top never repaints them.
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: Stack(children: [
                glow(p.glow1, const Alignment(-1.3, -1.1), 520),
                glow(p.glow2, const Alignment(1.4, -0.6), 480),
                glow(p.glow3, const Alignment(-0.6, 1.3), 520),
              ]),
            ),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            // Pages draw this behind their app bar, so the bar's height comes in as padding.
            child: SafeArea(
              left: false,
              right: false,
              bottom: false,
              child: LayoutBuilder(
                builder: (context, c) => Padding(padding: EdgeInsets.symmetric(horizontal: math.max(0, (c.maxWidth - maxWidth) / 2)), child: child),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A frosted card: blurred, translucent, with a light edge and a soft shadow.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.onLongPress, this.radius = 22, this.tint, this.borderColor});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double radius;

  /// A wash of colour over the glass (HeroGlassCard).
  final Gradient? tint;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: dark
            ? [BoxShadow(color: p.shadow, blurRadius: 28, offset: const Offset(0, 12))]
            // A raised edge: a tight contact shadow plus a soft, low drop.
            : [BoxShadow(color: p.shadow.withValues(alpha: 0.07), blurRadius: 2, offset: const Offset(0, 1)), BoxShadow(color: p.shadow.withValues(alpha: 0.20), blurRadius: 14, spreadRadius: -6, offset: const Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: r,
        // No live blur here: the only thing behind a card is the Aurora's soft
        // glows, which a blur barely changes, and a blur per card made every
        // scroll frame re-blur the screen once for each card on it.
        child: Material(
          color: p.glass,
          shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: borderColor ?? p.glassBorder)),
          child: Ink(
            // At night the glass catches a little light along its top, like frosted acrylic.
            decoration: tint != null
                ? BoxDecoration(gradient: tint, borderRadius: r)
                : dark
                    ? BoxDecoration(
                        borderRadius: r,
                        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.07), Colors.white.withValues(alpha: 0.0)], stops: const [0, 0.6]),
                      )
                    : null,
            child: InkWell(onTap: onTap, onLongPress: onLongPress, borderRadius: r, child: Padding(padding: padding, child: child)),
          ),
        ),
      ),
    );
  }
}

/// The card that leads a screen: bigger radius, an indigo-violet wash and an accent edge.
class HeroGlassCard extends StatelessWidget {
  const HeroGlassCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      radius: 24,
      padding: padding,
      onTap: onTap,
      borderColor: p.accent.withValues(alpha: 0.25),
      tint: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [p.accent.withValues(alpha: 0.10), p.accent2.withValues(alpha: 0.10), p.good.withValues(alpha: 0.04)],
      ),
      child: child,
    );
  }
}

/// The surface of the one tile that stands out: ink black in daylight, pearl at night. Text on it is [Palette.onAccent].
List<Color> inkGradient(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const [Color(0xFFFFFFFF), Color(0xFFE6E4EA)] : const [Color(0xFF2A2C2B), Color(0xFF111312)];

/// A small glass tile with one number and its label (Spent today, Water, Steps).
class BentoMiniCard extends StatelessWidget {
  const BentoMiniCard({super.key, required this.value, required this.label, this.emoji, this.color, this.onTap, this.inverse = false, this.size = 20});
  final String value;
  final String label;
  final String? emoji;
  final Color? color;
  final VoidCallback? onTap;

  /// The one tile that stands out: ink black in daylight, pearl at night.
  final bool inverse;

  /// How big the number is: 20 in a row of small tiles, bigger for headline stats.
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (inverse) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final fg = dark ? const Color(0xFF151615) : const Color(0xFFF9FAF7);
      final r = BorderRadius.circular(18);
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: inkGradient(context),
          ),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.5 : 0.3), blurRadius: 18, spreadRadius: -8, offset: const Offset(0, 10))],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: r,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (emoji != null) ...[Text(emoji!, style: const TextStyle(fontSize: 16)), const SizedBox(height: 6)],
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, maxLines: 1, style: AppType.metric(size: size, color: fg))),
                const SizedBox(height: 2),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg.withValues(alpha: 0.7), fontSize: 12, fontWeight: FontWeight.w500)),
              ]),
            ),
          ),
        ),
      );
    }
    return GlassCard(
      radius: 18,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (emoji != null) ...[Text(emoji!, style: const TextStyle(fontSize: 16)), const SizedBox(height: 6)],
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, maxLines: 1, style: AppType.metric(size: size, color: color ?? p.text))),
        const SizedBox(height: 2),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.faint, fontSize: 12, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

/// An emoji on a soft square of its area's colour.
class EmojiIconBox extends StatelessWidget {
  const EmojiIconBox(this.emoji, {super.key, required this.color, this.size = 36});
  final String emoji;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color.withValues(alpha: dark ? 0.18 : 0.12), borderRadius: BorderRadius.circular(size / 3)),
      child: Text(emoji, style: TextStyle(fontSize: size / 2)),
    );
  }
}

/// "🔥 12d": a small rounded pill for streaks and counts.
class StreakPill extends StatelessWidget {
  const StreakPill({super.key, required this.text, this.color, this.onTap});
  final String text;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.pal.warn;
    return Material(
      color: c.withValues(alpha: 0.14),
      shape: StadiumBorder(side: BorderSide(color: c.withValues(alpha: 0.28))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Text(text, style: TextStyle(color: context.pal.text, fontSize: 13, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular)),
        ),
      ),
    );
  }
}

/// An uppercase label over a group of cards, with an optional action on the right.
class SectionKicker extends StatelessWidget {
  const SectionKicker(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
      child: Row(children: [
        Expanded(child: Text(text.toUpperCase(), style: AppType.kicker(p.faint))),
        if (action != null)
          TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8), foregroundColor: p.accent),
            onPressed: onAction,
            child: Text(action!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }
}

/// A 1px line at 12% under a script heading or a quote.
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.width = 48});
  final double width;
  @override
  Widget build(BuildContext context) => Container(width: width, height: 1, color: context.pal.text.withValues(alpha: 0.12));
}

class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Expanded(child: Text(text, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: context.pal.text))),
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
        ]),
      );
}

class Stat extends StatelessWidget {
  const Stat({super.key, required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 12, color: context.pal.muted)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular, color: color ?? context.pal.text)),
      ]);
}

/// Page title with a muted line underneath. With [script], the title is set
/// in the calligraphy face (one warm moment a screen, like the greeting).
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.trailing, this.script = false, this.kicker});
  final String title;

  /// A small capitals label above the title ("YOUR DAY").
  final String? kicker;
  final String? subtitle;
  final Widget? trailing;
  final bool script;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 20),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (kicker != null) ...[Text(kicker!, style: AppType.kicker(p.muted)), const SizedBox(height: 6)],
            Text(title, style: script ? AppType.script(size: 32, color: p.text) : TextStyle(fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -1.1, height: 1.1, color: p.text)),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: TextStyle(color: p.muted, fontSize: 14)),
            ],
          ]),
        ),
        ?trailing,
      ]),
    );
  }
}

void toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(message)));

/// Brushed silver for the daylight canvas: broad bands of light and shade
/// across the screen, a fine vertical grain, and a faint sheen at the top.
class _BrushedMetal extends CustomPainter {
  const _BrushedMetal(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          colors: dark
              ? const [Color(0xFF252526), Color(0xFF1B1B1C), Color(0xFF262627), Color(0xFF3A3A3B), Color(0xFF2E2E2F), Color(0xFF1F1F20), Color(0xFF262627)]
              : const [Color(0xFFCBCBCA), Color(0xFFC2C2C1), Color(0xFFD6D6D5), Color(0xFFEDEDEC), Color(0xFFE2E2E1), Color(0xFFCECECD), Color(0xFFD3D3D2)],
          stops: const [0, 0.2, 0.38, 0.5, 0.6, 0.8, 1],
        ).createShader(r),
    );
    final grain = Paint()..color = Color(dark ? 0x04FFFFFF : 0x08FFFFFF);
    for (var x = 0.0; x < size.width; x += 9) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 2, size.height), grain);
    }
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dark ? const [Color(0x05FFFFFF), Color(0x00FFFFFF), Color(0x33000000)] : const [Color(0x1FFFFFFF), Color(0x00FFFFFF), Color(0x08000000)], stops: const [0, 0.45, 1])
            .createShader(r),
    );
  }

  @override
  bool shouldRepaint(_BrushedMetal old) => old.dark != dark;
}
