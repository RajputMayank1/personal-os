import 'package:flutter/material.dart';

import '../../core/focus.dart';
import '../../core/glass.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';

/// First run: "What do you want to improve?" The answer decides which areas
/// show at first; the rest can be switched on any time from Me.
class FocusPickScreen extends StatefulWidget {
  const FocusPickScreen({super.key, required this.onDone, this.initial = const {}});
  final VoidCallback onDone;
  final Set<String> initial;

  @override
  State<FocusPickScreen> createState() => _FocusPickScreenState();
}

class _FocusPickScreenState extends State<FocusPickScreen> {
  late final Set<String> _picked = {...widget.initial};
  bool _saving = false;

  static const _colors = <String, List<Color>>{
    'habits': [Color(0xFF2F9E44), Color(0xFF20C997)],
    'money': [Color(0xFFF08C00), Color(0xFFFFC078)],
    'mood': [Color(0xFFE64980), Color(0xFFF783AC)],
    'study': [Color(0xFF4C6EF5), Color(0xFF7048E8)],
    'fitness': [Color(0xFF1098AD), Color(0xFF3BC9DB)],
  };

  Future<void> _save(Set<String> hidden) async {
    setState(() => _saving = true);
    try {
      await Prefs.setHidden(hidden);
    } catch (_) {
      // Keep going: the areas are only a starting point, and Settings can fix it.
    }
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Aurora(
        child: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 28, 20, 16), children: [
                Text('👋', style: const TextStyle(fontSize: 40)),
                const SizedBox(height: 12),
                Text('What do you want to improve?', style: TextStyle(fontSize: 28, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: p.text)),
                const SizedBox(height: 8),
                Text("Pick one or more. We'll keep the app simple and show just these. You can add more any time.", style: TextStyle(color: p.muted, fontSize: 15, height: 1.35)),
                const SizedBox(height: 22),
                for (final f in focusAreas) ...[
                  _Choice(area: f, colors: _colors[f.id]!, selected: _picked.contains(f.id), onTap: () => setState(() => _picked.contains(f.id) ? _picked.remove(f.id) : _picked.add(f.id))),
                  const SizedBox(height: 10),
                ],
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), backgroundColor: p.accent, foregroundColor: p.onAccent, textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  onPressed: _picked.isEmpty || _saving ? null : () => _save(hiddenForFocus(_picked)),
                  child: _saving
                      ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: p.onAccent))
                      : Text(_picked.isEmpty ? 'Pick at least one' : "Let's go"),
                ),
                TextButton(onPressed: _saving ? null : () => _save({}), child: Text('Show me everything', style: TextStyle(color: p.muted))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.area, required this.colors, required this.selected, required this.onTap});
  final FocusArea area;
  final List<Color> colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = BorderRadius.circular(22);
    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedScale(
        scale: selected ? 1.0 : 0.98,
        duration: const Duration(milliseconds: 160),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            borderRadius: r,
            border: Border.all(color: selected ? colors.first : p.glassBorder, width: selected ? 2 : 1),
            gradient: selected ? LinearGradient(colors: [colors.first.withValues(alpha: 0.18), colors.last.withValues(alpha: 0.08)]) : null,
            color: selected ? null : p.glass,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: r,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight)),
                    child: Text(area.emoji, style: const TextStyle(fontSize: 26)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(area.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.text)),
                      const SizedBox(height: 2),
                      Text(area.blurb, style: TextStyle(color: p.muted, fontSize: 13)),
                    ]),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: selected
                        ? Icon(Icons.check_circle, key: const ValueKey(1), color: colors.first, size: 26)
                        : Icon(Icons.circle_outlined, key: const ValueKey(0), color: p.muted.withValues(alpha: 0.5), size: 26),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
