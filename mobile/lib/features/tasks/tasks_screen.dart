import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import 'task_calc.dart';

/// Every open task: overdue, today, next 7 days, later and the inbox.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, required this.reload});

  /// Bumped by the shell's + button after a task is added.
  final ValueNotifier<int> reload;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<Task>? _tasks;
  final _quick = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.reload.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.reload.removeListener(_load);
    super.dispose();
  }

  Object? _error;
  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final t = await Api.instance.openTasks();
      if (mounted) setState(() => _tasks = t);
    } catch (e) {
      if (!mounted) return;
      if (_tasks == null) return setState(() => _error = e);
      toast(context, "Couldn't refresh. Pull down to try again.");
    }
  }

  Future<void> _quickAdd() async {
    final title = _quick.text.trim();
    if (title.isEmpty) return;
    _quick.clear();
    try {
      await Api.instance.addTask(title: title.length > 200 ? title.substring(0, 200) : title);
      _load();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _complete(Task t) async {
    HapticFeedback.lightImpact();
    setState(() => _tasks!.remove(t));
    try {
      await Api.instance.setTaskDone(t.id, true);
      if (mounted) toast(context, t.repeat != null ? 'Done. The next one is on the list.' : 'Done');
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final s = _tasks == null ? null : TaskSections(_tasks!, today);
    Widget section(String title, List<Task> list, {Color? color}) => list.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GlassCard(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: CardTitle(title, trailing: Text('${list.length}', style: TextStyle(color: color ?? p.muted, fontWeight: FontWeight.w600))),
                ),
                for (final t in list) _TaskRow(task: t, today: today, onDone: () => _complete(t), onDeleted: _load),
              ]),
            ),
          );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
        PageHeader(title: 'Tasks', subtitle: s == null ? null : '${s.overdue.length + s.today.length} for today'),
        TextField(
          controller: _quick,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _quickAdd(),
          decoration: InputDecoration(
            hintText: 'Add to inbox…',
            prefixIcon: const Icon(Icons.inbox_outlined),
            suffixIcon: IconButton(icon: const Icon(Icons.tune), tooltip: 'With a date', onPressed: () async {
              if (await showTaskSheet(context, title: _quick.text) == true) {
                _quick.clear();
                _load();
              }
            }),
          ),
        ),
        const SizedBox(height: 12),
        if (s == null && _error != null) LoadError(error: _error, onRetry: _load),
        if (s == null && _error == null) const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
        if (s != null) ...[
          section('Overdue', s.overdue, color: p.bad),
          section('Today', s.today),
          section('Next 7 days', s.next7),
          section('Later', s.later),
          section('Inbox', s.inbox),
          if (_tasks!.isEmpty)
            const EmptyState(emoji: '🌤️', title: 'All clear', hint: 'Add a task above, or enjoy the quiet.'),
        ],
      ]),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.today, required this.onDone, required this.onDeleted});
  final Task task;
  final String today;
  final VoidCallback onDone;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final overdue = task.dueDate != null && task.dueDate!.compareTo(today) < 0;
    final meta = [
      if (task.dueDate != null) dueLabel(task, today),
      if (task.repeat != null) '↻ ${repeatLabels[task.repeat]}',
      if (task.focusDate == today) 'Top 3',
      for (final t in task.tags) '#$t',
    ];
    return Dismissible(
      key: ValueKey(task.id),
      direction: DismissDirection.endToStart,
      background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: Icon(Icons.delete_outline, color: p.bad)),
      onDismissed: (_) async {
        try {
          await Api.instance.deleteTask(task.id);
        } catch (e) {
          if (context.mounted) toast(context, friendlyError(e));
        }
        onDeleted();
      },
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: IconButton(
          onPressed: onDone,
          icon: Icon(Icons.radio_button_unchecked, color: task.priority == 1 ? p.bad : task.priority >= 4 ? p.muted : p.accent),
        ),
        title: Text(task.title, style: TextStyle(color: p.text, fontSize: 15)),
        subtitle: meta.isEmpty ? null : Text(meta.join(' · '), style: TextStyle(color: overdue ? p.bad : p.muted, fontSize: 12)),
        trailing: task.priority == 1 ? Icon(Icons.flag, size: 16, color: p.bad) : null,
      ),
    );
  }
}

/// New task with a due date, time, repeat and priority. Returns true when saved.
Future<bool?> showTaskSheet(BuildContext context, {String title = ''}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => _TaskSheet(title: title));

class _TaskSheet extends StatefulWidget {
  const _TaskSheet({required this.title});
  final String title;
  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  late final _title = TextEditingController(text: widget.title);
  String? _due = todayIso();
  TimeOfDay? _time;
  String? _repeat;
  int _priority = 2;
  bool _top = false;
  bool _busy = false;

  Future<void> _save() async {
    final t = _title.text.trim();
    if (t.isEmpty) return toast(context, 'Give the task a title');
    setState(() => _busy = true);
    try {
      final today = todayIso();
      if (_top && (await Api.instance.topTasks(today)).length >= 3) throw const ApiError('Today already has 3 top tasks');
      await Api.instance.addTask(
        title: t.length > 200 ? t.substring(0, 200) : t,
        dueDate: _due,
        dueTime: _due == null || _time == null ? null : '${_time!.hour.toString().padLeft(2, '0')}:${_time!.minute.toString().padLeft(2, '0')}',
        priority: _priority,
        repeat: _repeat,
        focusDate: _top ? today : null,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = todayIso();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _title, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Task')),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ChoiceChip(label: const Text('Today'), selected: _due == today, onSelected: (_) => setState(() => _due = today)),
            ChoiceChip(label: const Text('Tomorrow'), selected: _due == addDays(today, 1), onSelected: (_) => setState(() => _due = addDays(today, 1))),
            ChoiceChip(
              label: Text(_due != null && _due != today && _due != addDays(today, 1) ? _due!.substring(5) : 'Pick a date'),
              selected: _due != null && _due != today && _due != addDays(today, 1),
              onSelected: (_) async {
                final d = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                if (d != null) setState(() => _due = isoDate(d));
              },
            ),
            ChoiceChip(label: const Text('No date'), selected: _due == null, onSelected: (_) => setState(() => _due = null)),
          ]),
          if (_due != null) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              ActionChip(
                avatar: const Icon(Icons.schedule, size: 16),
                label: Text(_time == null ? 'Add a time' : _time!.format(context)),
                onPressed: () async {
                  final t = await showTimePicker(context: context, initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0));
                  setState(() => _time = t);
                },
              ),
              for (final r in repeatLabels.entries)
                ChoiceChip(label: Text(r.value), selected: _repeat == r.key, onSelected: (on) => setState(() => _repeat = on ? r.key : null)),
            ]),
          ],
          const SizedBox(height: 12),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: 1, label: Text('High')), ButtonSegment(value: 2, label: Text('Normal')), ButtonSegment(value: 4, label: Text('Low'))],
            selected: {_priority},
            onSelectionChanged: (s) => setState(() => _priority = s.first),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text("One of today's top 3"), value: _top, onChanged: (v) => setState(() => _top = v)),
          const SizedBox(height: 8),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Adding…' : 'Add task')),
        ]),
      ),
    );
  }
}
