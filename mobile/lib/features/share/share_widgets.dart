import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'card_paint.dart';

/// Round swatches for the card styles, with "Mix" (a different style per card) where it fits.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key, required this.value, required this.onChanged, this.withMix = false});
  final String value;
  final bool withMix;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget swatch(String id, String name, Gradient g) {
      final on = id == value;
      return Semantics(
        selected: on,
        button: true,
        label: '$name style',
        child: GestureDetector(
          onTap: () => onChanged(id),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 46,
              height: 46,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? p.accent : Colors.transparent, width: 2)),
              child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: g)),
            ),
            const SizedBox(height: 4),
            Text(name, style: TextStyle(fontSize: 11, color: on ? p.text : p.muted, fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
          ]),
        ),
      );
    }

    return Wrap(spacing: 14, runSpacing: 10, children: [
      if (withMix) swatch('mix', 'Mix', SweepGradient(colors: [for (final t in shareThemes) t.glows[0], shareThemes.first.glows[0]])),
      for (final t in shareThemes) swatch(t.id, t.name, LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [t.bg[0], t.glows[1], t.ink[0]], stops: const [0, 0.6, 1])),
    ]);
  }
}
