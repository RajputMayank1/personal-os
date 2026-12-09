import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'habit_calc.dart';
import 'habit_colors.dart';
import 'habit_ideas.dart';
import 'habits_screen.dart';
import 'habits_store.dart';

const _times = {'any': 'Anytime', 'morning': 'Morning', 'afternoon': 'Afternoon', 'evening': 'Evening'};

/// Ready-made habits by what they help with. Tap one to add it, set up the
/// way that tends to work; you can change anything before saving.
class HabitIdeasScreen extends StatelessWidget {
  const HabitIdeasScreen({super.key, required this.store});
  final HabitsStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final p = context.pal;
    final have = {for (final h in store.habits) h.name.toLowerCase()};
    return AreaPage(
      title: 'Habit ideas',
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 48), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text('Start small. Pick one or two, not ten.', style: TextStyle(color: p.muted)),
        ),
        for (final c in ideaCategories) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Row(children: [
              GradientIcon(c.emoji, colors: [habitColor(c.color, p.accent), habitColor(c.color, p.accent)], size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.title, style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 16)),
                  Text(c.tagline, style: TextStyle(color: p.muted, fontSize: 12)),
                ]),
              ),
            ]),
          ),
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: c.ideas.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final idea = c.ideas[i];
                final added = have.contains(idea.name.toLowerCase());
                final color = habitColor(c.color, p.accent);
                return SizedBox(
                  width: 220,
                  child: GlassCard(
                    padding: const EdgeInsets.all(14),
                    onTap: added
                        ? null
                        : () => showAddHabit(context, store, idea: idea, color: c.color),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(idea.emoji, style: const TextStyle(fontSize: 22)),
                        const Spacer(),
                        added ? Pill('Added', color: p.good) : Icon(Icons.add_circle_outline, color: color, size: 20),
                      ]),
                      const SizedBox(height: 6),
                      Text(idea.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: p.text)),
                      Text(
                        [
                          if (idea.kind == 'quit') 'Quit',
                          describeDays(idea.days),
                          _times[idea.time] ?? '',
                          if (idea.goalValue != null) '${idea.goalValue} ${idea.goalUnit ?? ''}'.trim(),
                        ].where((s) => s.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Expanded(child: Text(idea.tip, maxLines: 3, overflow: TextOverflow.fade, style: TextStyle(color: p.muted, fontSize: 12))),
                    ]),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
      ]),
    );
  }
}
