import 'package:flutter/material.dart';

import '../../core/focus.dart';
import '../../core/glass.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';

/// First run: "What do you want to improve?" The answer decides which spaces
/// show at first, and the more you pick, the more the home page shows. The
/// rest can be switched on any time from Me.
class FocusPickScreen extends StatefulWidget {
  const FocusPickScreen({super.key, required this.onDone, this.initial = const {}});
  final VoidCallback onDone;
  final Set<String> initial;

  @override
  State<FocusPickScreen> createState() => _FocusPickScreenState();
}

class _FocusPickScreenState extends State<FocusPickScreen> {
  late final Set<String> _picked = {...widget.initial};
  String? _last;
  bool _saving = false;

  static const _colors = <String, Color>{
    'habits': Color(0xFF16A34A),
    'money': Color(0xFF0D9488),
    'mood': Color(0xFFD97706),
    'fitness': Color(0xFFE11D48),
    'study': Color(0xFF5B5CE6),
    'goals': Color(0xFFEA580C),
    'notes': Color(0xFF8B5CF6),
    'life': Color(0xFF0891B2),
    'travel': Color(0xFF0EA5E9),
  };

  void _toggle(String id) => setState(() {
        if (_picked.remove(id)) {
          if (_last == id) _last = null;
        } else {
          _picked.add(id);
          _last = id;
        }
      });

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
    final all = _picked.length == focusAreas.length;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Aurora(
        child: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 16), children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('WELCOME TO SELFSTACKER', style: AppType.kicker(p.faint)),
                    const SizedBox(height: 6),
                    Text('Make it yours', style: AppType.script(size: 40, color: p.text)),
                    const SizedBox(height: 8),
                    const Hairline(width: 56),
                    const SizedBox(height: 14),
                    Text('What do you want to improve?', style: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: p.text)),
                    const SizedBox(height: 6),
                    Text(
                      'Pick as many spaces as you like. The more you pick, the more your home page shows: more cards, more shortcuts, more of your life in one place.',
                      style: TextStyle(color: p.muted, fontSize: 14, height: 1.4),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => setState(() {
                      if (all) {
                        _picked.clear();
                        _last = null;
                      } else {
                        _picked.addAll(focusAreas.map((f) => f.id));
                        _last = null;
                      }
                    }),
                    child: Text(all ? 'Clear all' : 'Pick all', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
                LayoutBuilder(builder: (context, c) {
                  final cols = (c.maxWidth / 240).floor().clamp(2, 3);
                  final w = (c.maxWidth - 10 * (cols - 1)) / cols;
                  return Wrap(spacing: 10, runSpacing: 10, children: [
                    for (final f in focusAreas)
                      SizedBox(
                        width: w,
                        child: _Choice(area: f, color: _colors[f.id] ?? p.accent, selected: _picked.contains(f.id), onTap: () => _toggle(f.id)),
                      ),
                  ]);
                }),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _HomePreview(picked: _picked, last: _last),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  onPressed: _picked.isEmpty || _saving ? null : () => _save(hiddenForFocus(_picked)),
                  child: _saving
                      ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: p.onAccent))
                      : Text(_picked.isEmpty ? 'Pick at least one' : 'Build my home page'),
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

/// "Your home page: 9 cards · 7 spaces", a meter that fills as you pick, and
/// what the last pick added.
class _HomePreview extends StatelessWidget {
  const _HomePreview({required this.picked, required this.last});
  final Set<String> picked;
  final String? last;

  static String _mood(int n) => switch (n) {
        0 => 'Pick a space to see what your home page gets',
        1 || 2 => 'A calm, simple start. Pick more to see more.',
        3 || 4 || 5 => 'A fuller home page. Keep going if you like.',
        _ when n < focusAreas.length => 'Most of your life, one tap away',
        _ => 'Your whole life in one place',
      };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (cards, spaces) = homeFor(picked);
    final added = last == null ? null : focusAreas.firstWhere((f) => f.id == last);
    final addedItems = added == null ? const <String>[] : [...added.cards, ...added.spaces];
    return HeroGlassCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text('YOUR HOME PAGE', style: AppType.kicker(p.faint))),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
            child: Text(
              '${cards.length} cards · ${spaces.length + baseSpaces} spaces',
              key: ValueKey('${cards.length}-${spaces.length}'),
              style: AppType.metric(size: 15, color: p.text),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 0; i < focusAreas.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: AnimatedContainer(
                duration: Duration(milliseconds: 180 + i * 30),
                height: 6,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: i < picked.length ? LinearGradient(colors: [p.accent, Color.lerp(p.accent2, p.good, i / focusAreas.length)!]) : null,
                  color: i < picked.length ? null : p.text.withValues(alpha: 0.08),
                ),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: addedItems.isEmpty
              ? Text(_mood(picked.length), key: ValueKey('m${picked.length}'), style: AppType.serif(size: 15, color: p.text, weight: FontWeight.w500, italic: true))
              : Wrap(
                  key: ValueKey('a$last'),
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final x in addedItems.take(4))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: p.good.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
                        child: Text('+ $x', style: TextStyle(color: p.text, fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
        ),
      ]),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.area, required this.color, required this.selected, required this.onTap});
  final FocusArea area;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = BorderRadius.circular(20);
    final more = area.cards.length + area.spaces.length;
    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedScale(
        scale: selected ? 1.0 : 0.98,
        duration: const Duration(milliseconds: 160),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          // Taller for people who use bigger text.
          height: 90 + MediaQuery.textScalerOf(context).scale(74),
          decoration: BoxDecoration(
            borderRadius: r,
            border: Border.all(color: selected ? color : p.glassBorder, width: selected ? 2 : 1),
            gradient: selected ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.alphaBlend(color.withValues(alpha: 0.12), p.surface), Color.alphaBlend(color.withValues(alpha: 0.03), p.surface)]) : null,
            color: selected ? null : p.glass,
            boxShadow: selected ? [BoxShadow(color: color.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6))] : [BoxShadow(color: p.shadow, blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: r,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    EmojiIconBox(area.emoji, color: color, size: 40),
                    const SizedBox(width: 6),
                    if (!area.featured) const Spacer(),
                    if (area.featured)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                        child: Text('★ Popular', style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ),
                      ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: selected
                          ? Icon(Icons.check_circle, key: const ValueKey(1), color: color, size: 24)
                          : Icon(Icons.circle_outlined, key: const ValueKey(0), color: p.faint, size: 24),
                    ),
                  ]),
                  const Spacer(),
                  Text(area.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
                  const SizedBox(height: 2),
                  Text(area.blurb, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12, height: 1.3)),
                  const SizedBox(height: 4),
                  Text('+$more on your home page', style: TextStyle(color: selected ? color : p.faint, fontSize: 11, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
