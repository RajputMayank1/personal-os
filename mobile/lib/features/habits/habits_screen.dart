import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import '../cairn/weekly_cairn_shelf.dart';
import '../streaks/streaks.dart';
import 'habit_calc.dart';
import 'habit_colors.dart';
import 'habit_detail_screen.dart';
import 'habit_ideas.dart';
import 'habit_ideas_screen.dart';
import 'habit_tile.dart';
import 'habits_store.dart';

class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key, required this.store});
  final HabitsStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = context.pal;
        final t = store.today;
        final due = store.dueOn(t);
        final done = due.where((h) => store.logFor(h.id, t)?.status == 'done').length;
        return RefreshIndicator(
          onRefresh: store.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
            children: [
              if (!store.loading && store.habits.isNotEmpty) ...[
                WeeklyCairnShelf(store: store),
                const SizedBox(height: 4),
              ],
              PageHeader(
                title: 'Habits',
                subtitle: store.loading || store.failed ? null : store.habits.isEmpty ? 'Small things, done daily' : due.isEmpty ? 'Nothing due today' : '$done of ${due.length} done today',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton.filledTonal(tooltip: 'Habit ideas', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HabitIdeasScreen(store: store))), icon: const Icon(Icons.auto_awesome_outlined)),
                  const SizedBox(width: 6),
                  FilledButton.icon(onPressed: () => showAddHabit(context, store), icon: const Icon(Icons.add), label: const Text('New')),
                ]),
              ),
              if (store.loading) const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
              if (store.failed) LoadError(error: store.error, onRetry: store.load),
              if (!store.loading && !store.failed && store.habits.isEmpty)
                EmptyState(
                  emoji: '🌱',
                  title: 'Start with one small habit',
                  hint: 'Tick it off each day and watch the streak grow.',
                  action: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                    FilledButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HabitIdeasScreen(store: store))), child: const Text('Browse ideas')),
                    OutlinedButton(onPressed: () => showAddHabit(context, store), child: const Text('Make my own')),
                  ]),
                ),
              for (final h in store.habits) ...[
                _HabitRow(habit: h, store: store),
                const SizedBox(height: 10),
              ],
              if (store.habits.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Tap a day to tick it, long-press a day to skip it or use a streak freeze 🧊. Tap a habit for its calendar.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
                ),
              const SizedBox(height: 8),
              HabitMoreLinks(store: store),
            ],
          ),
        );
      },
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.habit, required this.store});
  final Habit habit;
  final HabitsStore store;

  /// Long-press a day: mark it done, skip it, or spend a streak freeze on a
  /// day you missed (two a month per habit; the database keeps count).
  Future<void> _dayMenu(BuildContext context, String d) async {
    final p = context.pal;
    final current = store.logFor(habit.id, d)?.status;
    final usedThisMonth = store.logs[habit.id]?.values.where((l) => l.status == 'freeze' && l.date.substring(0, 7) == d.substring(0, 7)).length ?? 0;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text('${habit.emoji ?? ''} ${habit.name}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(longDate(d))),
          ListTile(leading: Icon(Icons.check_circle, color: p.good), title: const Text('Done'), onTap: () => Navigator.pop(context, 'done')),
          if (d != store.today)
            ListTile(
              leading: const Text('🧊', style: TextStyle(fontSize: 22)),
              title: const Text('Use a streak freeze'),
              subtitle: Text('${(habitFreezes() - usedThisMonth).clamp(0, habitFreezes())} of ${habitFreezes()} left this month. Keeps your streak without counting as done.'),
              enabled: usedThisMonth < habitFreezes() || current == 'freeze',
              onTap: () => Navigator.pop(context, 'freeze'),
            ),
          ListTile(leading: Icon(Icons.redo, color: p.muted), title: const Text('Skip'), subtitle: const Text('Breaks the streak, but honestly'), onTap: () => Navigator.pop(context, 'skip')),
          if (current != null) ListTile(leading: Icon(Icons.clear, color: p.muted), title: const Text('Clear'), onTap: () => Navigator.pop(context, 'clear')),
        ]),
      ),
    );
    if (choice == null) return;
    try {
      await store.setStatus(habit, d, choice == 'clear' ? null : choice);
      if (choice == 'freeze' && context.mounted) toast(context, 'Streak frozen for ${longDate(d)} 🧊');
    } catch (e) {
      if (context.mounted) toast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final color = habitColor(habit.color, p.accent);
    final days = [for (var i = 6; i >= 0; i--) addDays(store.today, -i)];
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(habit.emoji ?? '•', style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
             behavior: HitTestBehavior.opaque,
             onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HabitDetailScreen(habit: habit, store: store))),
             child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(habit.name, style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
              Text(
                [describeDays(habit.days, habit.perWeek), timeOfDayLabels[habit.timeOfDay]!, if (store.streak(habit) > 0) '🔥 ${store.streak(habit)} ${habit.perWeek != null ? 'week' : 'day'} streak'].join(' · '),
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
             ]),
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: p.muted),
            onSelected: (v) async {
              if (v == 'open') {
                Navigator.push(context, MaterialPageRoute(builder: (_) => HabitDetailScreen(habit: habit, store: store)));
              } else if (v == 'edit') {
                showAddHabit(context, store, edit: habit);
              } else if (v == 'archive') {
                try {
                  await store.archive(habit);
                  if (context.mounted) toast(context, 'Archived. Its history is kept.');
                } catch (e) {
                  if (context.mounted) toast(context, friendlyError(e));
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'open', child: Text('Calendar and stats')),
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'archive', child: Text('Archive')),
            ],
          ),
        ]),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final d in days)
              _DayDot(
                date: d,
                due: habit.isDue(d, weekdayBit(d)),
                status: store.logFor(habit.id, d)?.status,
                color: color,
                isToday: d == store.today,
                onTap: () async {
                  final s = store.logFor(habit.id, d)?.status;
                  try {
                    await store.setStatus(habit, d, s == 'done' ? null : 'done');
                  } catch (e) {
                    if (context.mounted) toast(context, friendlyError(e));
                  }
                },
                onLongPress: habit.isDue(d, weekdayBit(d)) ? () => _dayMenu(context, d) : null,
              ),
            const SizedBox(width: 8),
          ],
        ),
      ]),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.date, required this.due, required this.status, required this.color, required this.isToday, required this.onTap, this.onLongPress});
  final String date;
  final bool due;
  final String? status;
  final Color color;
  final bool isToday;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final done = status == 'done';
    final kept = status == 'freeze' || status == 'pause';
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(children: [
        Text(weekdayShort[weekdayBit(date)].substring(0, 1), style: TextStyle(fontSize: 11, color: isToday ? p.accent : p.muted, fontWeight: isToday ? FontWeight.w700 : null)),
        const SizedBox(height: 4),
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? color : kept ? color.withValues(alpha: 0.25) : Colors.transparent,
            border: Border.all(color: done ? color : (due ? p.border : p.border.withValues(alpha: 0.4)), width: isToday ? 2 : 1),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
              : status == 'skip'
                  ? Icon(Icons.remove, size: 14, color: p.muted)
                  : Text('${parseIso(date).day}', style: TextStyle(fontSize: 11, color: due ? p.text : p.muted)),
        ),
      ]),
    );
  }
}

/// Today's due habits, grouped by time of day. Used on Today.
class TodayHabits extends StatelessWidget {
  const TodayHabits({super.key, required this.store});
  final HabitsStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final p = context.pal;
          final due = store.dueOn(store.today);
          final done = due.where((h) => store.logFor(h.id, store.today)?.status == 'done').length;
          return GlassCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardTitle('Habits', trailing: due.isEmpty ? null : Text('$done/${due.length}', style: TextStyle(color: p.muted, fontWeight: FontWeight.w600))),
              if (due.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: done / due.length, minHeight: 6, backgroundColor: p.surface2, color: p.good),
                  ),
                ),
              if (store.loading) const LinearProgressIndicator(),
              if (!store.loading && due.isEmpty)
                Row(children: [
                  Expanded(child: Text(store.habits.isEmpty ? 'No habits yet.' : 'Nothing due today.', style: TextStyle(color: p.muted))),
                  TextButton(onPressed: () => showAddHabit(context, store), child: const Text('Add a habit')),
                  TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HabitIdeasScreen(store: store))), child: const Text('Browse 49 ideas')),
                ]),
              for (final group in timeOfDayOrder)
                if (due.any((h) => h.timeOfDay == group)) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 2),
                    child: Text(timeOfDayLabels[group]!.toUpperCase(), style: TextStyle(fontSize: 11, letterSpacing: 0.8, color: p.muted, fontWeight: FontWeight.w600)),
                  ),
                  for (final h in due.where((h) => h.timeOfDay == group)) HabitTile(habit: h, store: store, date: store.today),
                ],
              if (due.isNotEmpty && done == due.length)
                Padding(padding: const EdgeInsets.only(top: 8), child: Text('🎉 All done for today', style: TextStyle(color: p.good, fontWeight: FontWeight.w600))),
            ]),
          );
        },
      );
}

const _emojis = ['💧', '🚶', '🏃', '📖', '🧘', '💪', '🥗', '😴', '✍️', '🧹', '💰', '🚭', '🍬', '📵', '🎯', '🌱'];

Future<void> showAddHabit(BuildContext context, HabitsStore store, {HabitIdea? idea, String? color, Habit? edit}) {
  return showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => _AddHabitSheet(store: store, idea: idea, color: color, edit: edit));
}

const autoFromChoices = {
  'workout': 'A workout',
  'focus': 'Focus time',
  'reading': 'Pages read',
  'steps': 'Steps',
  'water': 'Water',
};

class _AddHabitSheet extends StatefulWidget {
  const _AddHabitSheet({required this.store, this.idea, this.color, this.edit});
  final HabitsStore store;
  final HabitIdea? idea;
  final String? color;
  final Habit? edit;
  @override
  State<_AddHabitSheet> createState() => _AddHabitSheetState();
}

class _AddHabitSheetState extends State<_AddHabitSheet> {
  final _name = TextEditingController();
  final _goal = TextEditingController();
  final _unit = TextEditingController();
  String _emoji = '🌱';
  String _kind = 'build';
  String _time = 'any';
  String _color = 'blue';
  int _days = 127;
  int? _perWeek;
  String? _autoFrom;
  String? _goalId;
  final _money = TextEditingController();
  List<Map<String, dynamic>> _goals = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Rows.instance.list('goals', eq: {'status': 'active'}).then((g) => mounted ? setState(() => _goals = g) : null).catchError((_) {});
    final e = widget.edit;
    if (e != null) {
      _name.text = e.name;
      _emoji = e.emoji ?? _emoji;
      _kind = e.kind;
      _time = e.timeOfDay;
      _color = habitColorNames.contains(e.color) ? e.color! : _color;
      _days = e.days;
      _perWeek = e.perWeek;
      _autoFrom = e.autoFrom;
      _goalId = e.goalId;
      if (e.goalValue != null) _goal.text = '${e.goalValue}';
      if (e.goalUnit != null) _unit.text = e.goalUnit!;
      if (e.moneyPerDay != null) _money.text = '${e.moneyPerDay}';
      return;
    }
    final i = widget.idea;
    if (i == null) return;
    _name.text = i.name;
    _emoji = i.emoji;
    _kind = i.kind;
    _time = i.time;
    _days = i.days;
    if (i.goalValue != null) _goal.text = '${i.goalValue}';
    if (i.goalUnit != null) _unit.text = i.goalUnit!;
    if (habitColorNames.contains(widget.color)) _color = widget.color!;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return toast(context, 'Give the habit a name');
    if (_days == 0 && _perWeek == null) return toast(context, 'Pick at least one day');
    final goal = num.tryParse(_goal.text.trim());
    final money = num.tryParse(_money.text.trim());
    setState(() => _busy = true);
    try {
      final h = Habit(
        id: widget.edit?.id ?? '',
        name: name.length > 60 ? name.substring(0, 60) : name,
        emoji: _emoji,
        kind: _kind,
        days: _days,
        startDate: widget.edit?.startDate ?? todayIso(),
        color: _color,
        timeOfDay: _time,
        goalValue: goal != null && goal > 0 ? goal : null,
        goalUnit: goal != null && goal > 0 && _unit.text.trim().isNotEmpty ? _unit.text.trim() : null,
        perWeek: _kind == 'quit' ? null : _perWeek,
        moneyPerDay: money != null && money > 0 ? money : null,
        autoFrom: _autoFrom,
        goalId: _goalId,
      );
      if (widget.edit != null) {
        await widget.store.update(h);
      } else {
        await widget.store.add(h);
      }
      if (mounted) {
        Navigator.pop(context);
        toast(context, widget.edit != null ? 'Saved' : 'Added “$name”');
      }
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.edit != null ? 'Edit habit' : 'New habit', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.text)),
          const SizedBox(height: 14),
          TextField(controller: _name, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Name', hintText: 'Read 10 pages')),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final e in _emojis)
                GestureDetector(
                  onTap: () => setState(() => _emoji = e),
                  child: Container(
                    width: 44,
                    margin: const EdgeInsets.only(right: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: e == _emoji ? p.accentSoft : p.surface2),
                    child: Text(e, style: const TextStyle(fontSize: 20)),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: 'build', label: Text('Build')), ButtonSegment(value: 'quit', label: Text('Quit'))],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          const SizedBox(height: 12),
          if (_kind == 'build') ...[
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: false, label: Text('On set days')), ButtonSegment(value: true, label: Text('Times a week'))],
              selected: {_perWeek != null},
              onSelectionChanged: (v) => setState(() => _perWeek = v.first ? 3 : null),
            ),
            const SizedBox(height: 10),
          ],
          if (_perWeek != null && _kind == 'build') ...[
            Text('How many times a week, on any days', style: TextStyle(color: p.muted, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [for (var n = 1; n <= 6; n++) ChoiceChip(label: Text('$n×'), selected: _perWeek == n, onSelected: (_) => setState(() => _perWeek = n))]),
          ] else ...[
            Text('Days', style: TextStyle(color: p.muted, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [
              for (final d in [1, 2, 3, 4, 5, 6, 0])
                FilterChip(
                  label: Text(weekdayShort[d]),
                  selected: _days & (1 << d) != 0,
                  onSelected: (_) => setState(() => _days ^= (1 << d)),
                ),
            ]),
          ],
          const SizedBox(height: 12),
          Text('Time of day', style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final t in timeOfDayOrder) ChoiceChip(label: Text(timeOfDayLabels[t]!), selected: _time == t, onSelected: (_) => setState(() => _time = t)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final c in habitColorNames)
              GestureDetector(
                onTap: () => setState(() => _color = c),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: habitColor(c, p.accent), border: Border.all(color: c == _color ? p.text : Colors.transparent, width: 2)),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: _goal, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Daily goal (optional)', hintText: '30'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _unit, decoration: const InputDecoration(labelText: 'Unit', hintText: 'min'))),
          ]),
          if (_kind == 'build') ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _autoFrom,
              decoration: const InputDecoration(labelText: 'Tick it off for me when I log…', helperText: 'Uses the daily goal above when its unit fits (min, pages, steps, glasses, L).'),
              items: [const DropdownMenuItem<String?>(value: null, child: Text('Nothing (I’ll tick it)')), for (final e in autoFromChoices.entries) DropdownMenuItem<String?>(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _autoFrom = v),
            ),
            if (_goals.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _goals.any((g) => g['id'] == _goalId) ? _goalId : null,
                decoration: const InputDecoration(labelText: 'Towards a goal'),
                items: [const DropdownMenuItem<String?>(value: null, child: Text('No goal')), for (final g in _goals) DropdownMenuItem<String?>(value: '${g['id']}', child: Text('🎯 ${g['title']}', overflow: TextOverflow.ellipsis))],
                onChanged: (v) => setState(() => _goalId = v),
              ),
            ],
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _money,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: _kind == 'quit' ? 'What it costs you a day' : 'Money it saves you a day (optional)', helperText: 'Each day you keep it, that much counts as saved.'),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : widget.edit != null ? 'Save' : 'Add habit')),
        ]),
      ),
    );
  }
}
