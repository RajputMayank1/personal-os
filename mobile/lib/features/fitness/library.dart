import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'fitness_screen.dart';
import 'plan.dart';

/// Home or gym: two big cards, the picked one lit up.
class PlacePicker extends StatelessWidget {
  const PlacePicker({super.key, required this.value, required this.onChanged, this.compact = false});
  final String value;
  final ValueChanged<String> onChanged;

  /// Smaller, without the heading, for inside the goal form.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cards = IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, x) in workoutPlaces.indexed) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            selected: value == x.id,
            button: true,
            child: GlassCard(
              radius: 18,
              padding: EdgeInsets.all(compact ? 10 : 14),
              onTap: () => onChanged(x.id),
              borderColor: value == x.id ? p.accent.withValues(alpha: 0.7) : null,
              tint: value == x.id
                  ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.accent.withValues(alpha: 0.16), p.accent2.withValues(alpha: 0.10)])
                  : null,
              child: compact
                  ? Row(children: [
                      Text(x.emoji, style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(x.short, style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 14)),
                          Text(x.blurb, maxLines: 2, style: TextStyle(color: p.muted, fontSize: 11.5, height: 1.25)),
                        ]),
                      ),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(x.emoji, style: const TextStyle(fontSize: 30)),
                        const Spacer(),
                        Icon(value == x.id ? Icons.check_circle : Icons.circle_outlined, size: 22, color: value == x.id ? p.accent : p.faint),
                      ]),
                      const SizedBox(height: 10),
                      Text(x.label, style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(x.blurb, style: TextStyle(color: p.muted, fontSize: 12, height: 1.3)),
                    ]),
            ),
          ),
        ),
      ],
    ]));
    if (compact) return cards;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionKicker('Where are you training?'),
      cards,
    ]);
  }
}

/// Every exercise for home or gym, grouped by body part, each with its guide.
class ExerciseLibrary extends StatefulWidget {
  const ExerciseLibrary({super.key, required this.place, required this.level});
  final String place;
  final String level;

  @override
  State<ExerciseLibrary> createState() => _ExerciseLibraryState();
}

class _ExerciseLibraryState extends State<ExerciseLibrary> {
  late String _place = widget.place;
  String? _group;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final list = libraryFor(_place);
    final groups = [for (final g in bodyGroups) if (list.any((e) => bodyGroup(e) == g)) g];
    final shown = [for (final g in groups) if (_group == null || _group == g) ...list.where((e) => bodyGroup(e) == g)];
    String? last;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionKicker('${list.length} moves · tap one for how to do it'),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [for (final x in workoutPlaces) ButtonSegment(value: x.id, label: Text('${x.emoji}  ${x.short}'))],
        selected: {_place},
        onSelectionChanged: (s) => setState(() {
          _place = s.first;
          _group = null;
        }),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 36,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final g in [null, ...groups])
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(g ?? 'All'),
                selected: _group == g,
                showCheckmark: false,
                onSelected: (_) => setState(() {
                  _group = g;
                }),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 10),
      for (final e in shown) ...[
        if (_group == null && bodyGroup(e) != last)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
            child: Text(last = bodyGroup(e), style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 13)),
          ),
        Padding(padding: const EdgeInsets.only(bottom: 8), child: ExerciseCard(item: (exercise: e, dose: e.dose[widget.level] ?? e.dose.values.first))),
      ],
    ]);
  }
}

/// "Browse 26 gym exercises": opens the full library for a place.
class LibraryLink extends StatelessWidget {
  const LibraryLink({super.key, required this.place, required this.level});
  final String place;
  final String level;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final n = libraryFor(place).where((e) => e.role == 'main').length;
    final x = workoutPlaces.firstWhere((w) => w.id == place);
    return GlassCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExerciseLibraryScreen(place: place, level: level))),
      child: Row(children: [
        Icon(Icons.menu_book_rounded, size: 20, color: p.accent),
        const SizedBox(width: 10),
        Expanded(child: Text('Browse $n ${x.short.toLowerCase()} exercises', style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
        Text('Library', style: TextStyle(color: p.accent, fontSize: 13, fontWeight: FontWeight.w600)),
        Icon(Icons.chevron_right, color: p.accent, size: 20),
      ]),
    );
  }
}

/// Every home and gym exercise, with how-to guides.
class ExerciseLibraryScreen extends StatelessWidget {
  const ExerciseLibraryScreen({super.key, required this.place, required this.level});
  final String place;
  final String level;

  @override
  Widget build(BuildContext context) => AreaPage(
        title: 'Exercise library',
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [ExerciseLibrary(place: place, level: level)]),
      );
}
