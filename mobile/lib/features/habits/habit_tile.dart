import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import 'habit_colors.dart';
import 'habits_store.dart';

/// One habit for one day: tap to tick, long-press to skip.
class HabitTile extends StatelessWidget {
  const HabitTile({super.key, required this.habit, required this.store, required this.date, this.onOpen});
  final Habit habit;
  final HabitsStore store;
  final String date;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final log = store.logFor(habit.id, date);
    final status = log?.status;
    final done = status == 'done';
    final color = habitColor(habit.color, p.accent);
    final streak = store.streak(habit);
    final goal = habit.goalValue;
    final sub = <String>[
      if (goal != null) '${_fmt(log?.value ?? 0)} of ${_fmt(goal)} ${habit.goalUnit ?? ''}'.trim(),
      if (status == 'skip') 'Skipped',
      if (status == 'pause') 'Paused',
      if (habit.kind == 'quit') 'Quit habit',
      if (streak > 0) '🔥 $streak',
    ];

    Future<void> run(Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        if (context.mounted) toast(context, friendlyError(e));
      }
    }

    Future<void> tap() async {
      HapticFeedback.lightImpact();
      if (goal != null && !done) {
        final v = await _askAmount(context, habit, log?.value);
        if (v != null) await run(() => store.logAmount(habit, date, v));
        return;
      }
      await run(() => store.setStatus(habit, date, done ? null : 'done'));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: done ? color.withValues(alpha: 0.12) : p.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: tap,
          onLongPress: () => run(() => store.setStatus(habit, date, status == 'skip' ? null : 'skip')),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Text(habit.emoji ?? '•', style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: onOpen,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(habit.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: p.text,
                          decoration: status == 'skip' ? TextDecoration.lineThrough : null,
                        )),
                    if (sub.isNotEmpty) Text(sub.join(' · '), style: TextStyle(fontSize: 12, color: p.muted)),
                  ]),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? color : Colors.transparent,
                  border: Border.all(color: done ? color : (status == 'partial' ? color : p.border), width: 2),
                ),
                child: done
                    ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                    : status == 'partial'
                        ? Icon(Icons.more_horiz, size: 16, color: color)
                        : null,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

String _fmt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

Future<num?> _askAmount(BuildContext context, Habit h, num? current) {
  final c = TextEditingController(text: current == null ? '' : _fmt(current));
  return showDialog<num>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(h.name),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: 'How much today?', suffixText: '/ ${_fmt(h.goalValue!)} ${h.goalUnit ?? ''}'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, h.goalValue), child: const Text('All done')),
        FilledButton(onPressed: () => Navigator.pop(ctx, num.tryParse(c.text.trim()) ?? 0), child: const Text('Save')),
      ],
    ),
  );
}
