import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../habits/habits_screen.dart';
import '../habits/habits_store.dart';
import '../money/money_screen.dart';
import '../money/money_store.dart';
import '../tasks/tasks_screen.dart';

/// The sections of the Log tab that are switched on: (id, emoji, label).
List<(String, String, String)> logSections(Set<String> hidden) => [
      if (!hidden.contains('habits')) ('habits', '✅', 'Habits'),
      if (!hidden.contains('money')) ('money', '💸', 'Money'),
      ('tasks', '☑️', 'Tasks'),
    ];

/// The Log tab: habits, money and tasks, one tap apart.
class LogScreen extends StatelessWidget {
  const LogScreen({super.key, required this.section, required this.hidden, required this.onSection, required this.habits, required this.money, required this.tasksReload});
  final String section;
  final Set<String> hidden;
  final ValueChanged<String> onSection;
  final HabitsStore habits;
  final MoneyStore money;
  final ValueNotifier<int> tasksReload;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final list = logSections(hidden);
    var index = list.indexWhere((s) => s.$1 == section);
    if (index < 0) index = 0;
    return Column(children: [
      if (list.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: p.glass, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.glassBorder)),
            child: Row(children: [
              for (final (id, emoji, label) in list)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSection(id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: list[index].$1 == id ? p.surface : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: list[index].$1 == id ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 2))] : null,
                      ),
                      child: Semantics(
                        selected: list[index].$1 == id,
                        button: true,
                        child: Text(
                          '$emoji  $label',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: list[index].$1 == id ? p.text : p.muted, fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      Expanded(
        child: IndexedStack(index: index, children: [
          for (final (id, _, _) in list)
            KeyedSubtree(
              key: ValueKey(id),
              child: switch (id) {
                'habits' => HabitsScreen(store: habits),
                'money' => MoneyScreen(store: money),
                _ => TasksScreen(reload: tasksReload),
              },
            ),
        ]),
      ),
    ]);
  }
}
