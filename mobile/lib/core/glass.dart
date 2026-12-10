import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme.dart';

/// The soft coloured glows behind every page, like the web app's body background.
class Aurora extends StatelessWidget {
  const Aurora({super.key, required this.child});
  final Widget child;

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
    return ColoredBox(
      color: p.bg,
      child: Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: Stack(children: [
              glow(p.glow1, const Alignment(-1.3, -1.1), 520),
              glow(p.glow2, const Alignment(1.4, -0.6), 480),
              glow(p.glow3, const Alignment(-0.6, 1.3), 520),
            ]),
          ),
        ),
        Positioned.fill(child: child),
      ]),
    );
  }
}

/// A frosted card: blurred, translucent, with a light edge.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.onLongPress});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = BorderRadius.circular(22);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Material(
          color: p.glass,
          shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: p.glassBorder)),
          child: InkWell(onTap: onTap, onLongPress: onLongPress, borderRadius: r, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
  }
}

class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Expanded(child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: -0.2, color: context.pal.text))),
          ?trailing,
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
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: color ?? context.pal.text)),
      ]);
}

/// Page title, handwritten, with a muted line above it.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (subtitle != null) Text(subtitle!.toUpperCase(), style: TextStyle(color: context.pal.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
              const SizedBox(height: 2),
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => LinearGradient(colors: [context.pal.text, Color.lerp(context.pal.text, context.pal.accent2, 0.55)!]).createShader(r),
                child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: scriptStyle(36, context.pal.text)),
              ),
            ]),
          ),
          ?trailing,
        ]),
      );
}

void toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(message)));
