import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';

const projectColors = {
  'blue': Color(0xFF4C6EF5),
  'purple': Color(0xFF7048E8),
  'pink': Color(0xFFE64980),
  'red': Color(0xFFE03131),
  'orange': Color(0xFFF08C00),
  'yellow': Color(0xFFF59F00),
  'green': Color(0xFF2F9E44),
  'teal': Color(0xFF1098AD),
  'gray': Color(0xFF868E96),
};
const _statuses = {'planning': 'Planning', 'active': 'Active', 'paused': 'Paused', 'done': 'Done'};

bool _isDone(Map<String, dynamic> t) => t['status'] == 'completed';

Future<Map<String, dynamic>?> _projectForm(BuildContext context, {Map<String, dynamic> initial = const {}, Future<void> Function()? onDelete}) => showFormSheet(
      context,
      title: initial.isEmpty ? 'New project' : 'Edit project',
      fields: [
        const FormFieldSpec('emoji', 'Emoji', hint: '🚀'),
        const FormFieldSpec('name', 'Name', required: true),
        const FormFieldSpec('description', 'What does done look like?', kind: FieldKind.longText),
        FormFieldSpec('color', 'Colour', kind: FieldKind.choice, options: {for (final k in projectColors.keys) k: k[0].toUpperCase() + k.substring(1)}),
        const FormFieldSpec('status', 'Status', kind: FieldKind.choice, options: _statuses),
        const FormFieldSpec('start_date', 'Start', kind: FieldKind.date),
        const FormFieldSpec('due_date', 'Due', kind: FieldKind.date),
      ],
      initial: {'color': 'blue', 'status': 'active', ...initial},
      onDelete: onDelete,
    );

/// Projects with their tasks, like the web app's Projects page.
class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> with Loader {
  List<Map<String, dynamic>> _projects = [];
  Map<String, List<Map<String, dynamic>>> _tasks = {};
  bool _showDone = false;

  @override
  Future<void> fetch() async {
    final r = await Future.wait([Rows.instance.list('projects', order: 'created_at'), Rows.instance.list('tasks', order: 'sort_order')]);
    _projects = r[0].where((p) => p['status'] != 'archived' && p['parent_id'] == null).toList();
    _tasks = {};
    for (final t in r[1]) {
      final pid = t['project_id'] as String?;
      if (pid != null && t['parent_id'] == null) (_tasks[pid] ??= []).add(t);
    }
  }

  Future<void> _add() async {
    final v = await _projectForm(context);
    if (v == null || !mounted) return;
    if (await attempt(context, () => Rows.instance.insert('projects', v))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final open = _projects.where((x) => x['status'] != 'done').toList();
    final done = _projects.where((x) => x['status'] == 'done').toList();
    return AreaPage(
      title: 'Projects',
      fab: AddFab(onPressed: _add, label: 'Project'),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
                if (_projects.isEmpty)
                  EmptyState(
                    emoji: '🚀',
                    title: 'Break big things into steps',
                    hint: 'A project holds the tasks for one outcome, like "Launch the side project" or "Move flats".',
                    action: FilledButton(onPressed: _add, child: const Text('Start a project')),
                  ),
                for (final pr in open) ...[_ProjectCard(project: pr, tasks: _tasks[pr['id']] ?? const [], onChanged: reload), const SizedBox(height: 10)],
                if (done.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => setState(() => _showDone = !_showDone),
                    icon: Icon(_showDone ? Icons.expand_less : Icons.expand_more),
                    label: Text('Finished (${done.length})', style: TextStyle(color: p.muted)),
                  ),
                if (_showDone)
                  for (final pr in done) ...[_ProjectCard(project: pr, tasks: _tasks[pr['id']] ?? const [], onChanged: reload), const SizedBox(height: 10)],
              ]),
            ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project, required this.tasks, required this.onChanged});
  final Map<String, dynamic> project;
  final List<Map<String, dynamic>> tasks;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = projectColors[project['color']] ?? p.accent;
    final total = tasks.length, done = tasks.where(_isDone).length;
    final due = project['due_date'] as String?;
    final left = due == null ? null : parseIso(due).difference(parseIso(todayIso())).inDays;
    final next = tasks.where((t) => !_isDone(t)).take(2).toList();
    return GlassCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectScreen(project: project))).then((_) => onChanged()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          GradientIcon((project['emoji'] as String?) ?? '📁', colors: [c, c], size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${project['name']}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: p.text)),
              Row(children: [
                Pill(_statuses[project['status']] ?? '${project['status']}', color: project['status'] == 'paused' ? p.muted : c),
                if (left != null && project['status'] != 'done') ...[
                  const SizedBox(width: 6),
                  Pill(left < 0 ? '${-left}d overdue' : left == 0 ? 'Due today' : '${left}d left', color: left < 0 ? p.bad : left <= 7 ? p.warn : p.muted),
                ],
              ]),
            ]),
          ),
          Text(total == 0 ? '' : '${(done * 100 / total).round()}%', style: TextStyle(fontWeight: FontWeight.w700, color: c, fontSize: 18)),
        ]),
        if (total > 0) ...[const SizedBox(height: 12), Bar(done / total, color: c, height: 6)],
        if (next.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final t in next)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(children: [
                Icon(Icons.radio_button_unchecked, size: 14, color: p.muted),
                const SizedBox(width: 8),
                Expanded(child: Text('${t['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 13))),
              ]),
            ),
        ],
      ]),
    );
  }
}

/// One project: its outcome, progress and a checklist of tasks.
class ProjectScreen extends StatefulWidget {
  const ProjectScreen({super.key, required this.project});
  final Map<String, dynamic> project;

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> with Loader {
  late Map<String, dynamic> _p = widget.project;
  List<Map<String, dynamic>> _tasks = [];
  final _new = TextEditingController();

  String get _id => _p['id'] as String;

  @override
  Future<void> fetch() async {
    _tasks = (await Rows.instance.list('tasks', eq: {'project_id': _id}, order: 'sort_order')).where((t) => t['parent_id'] == null).toList();
    _tasks.sort((a, b) => (_isDone(a) ? 1 : 0) - (_isDone(b) ? 1 : 0));
  }

  @override
  void dispose() {
    _new.dispose();
    super.dispose();
  }

  Future<void> _addTask() async {
    final title = _new.text.trim();
    if (title.isEmpty) return;
    _new.clear();
    final ok = await attempt(context, () => Rows.instance.insert('tasks', {'title': title, 'project_id': _id, 'status': 'not_started', 'priority': 2, 'sort_order': _tasks.length}));
    if (ok) reload();
  }

  Future<void> _toggle(Map<String, dynamic> t) async {
    final done = !_isDone(t);
    final ok = await attempt(context, () => Rows.instance.update('tasks', {'id': t['id']}, {'status': done ? 'completed' : 'not_started', 'completed_at': done ? DateTime.now().toUtc().toIso8601String() : null}));
    if (ok) reload();
  }

  Future<void> _edit() async {
    final v = await _projectForm(context, initial: _p, onDelete: () async {
      await Rows.instance.delete('projects', {'id': _id});
      if (mounted) Navigator.pop(context);
    });
    if (v == null || !mounted) return;
    if (await attempt(context, () => Rows.instance.update('projects', {'id': _id}, v))) setState(() => _p = {..._p, ...v});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = projectColors[_p['color']] ?? p.accent;
    final done = _tasks.where(_isDone).length;
    final desc = _p['description'] as String?;
    return AreaPage(
      title: '${_p['emoji'] ?? '📁'} ${_p['name']}',
      actions: [IconButton(onPressed: _edit, icon: const Icon(Icons.edit_outlined))],
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 60), children: [
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(_tasks.isEmpty ? 'No tasks yet' : '$done of ${_tasks.length} done', style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 16))),
                    if (_p['due_date'] != null) Pill('Due ${longDate(_p['due_date'] as String)}', color: c),
                  ]),
                  const SizedBox(height: 10),
                  Bar(_tasks.isEmpty ? 0 : done / _tasks.length, color: c),
                  if (desc != null && desc.isNotEmpty) ...[const SizedBox(height: 12), Text(desc, style: TextStyle(color: p.muted))],
                ]),
              ),
              const SizedBox(height: 12),
              GlassCard(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 0, 4),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _new,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(hintText: 'Add a step…', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
                          onSubmitted: (_) => _addTask(),
                        ),
                      ),
                      IconButton(onPressed: _addTask, icon: Icon(Icons.add_circle, color: c)),
                    ]),
                  ),
                  for (final t in _tasks)
                    Dismissible(
                      key: ValueKey(t['id']),
                      direction: DismissDirection.endToStart,
                      background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: Icon(Icons.delete_outline, color: p.bad)),
                      onDismissed: (_) async {
                        setState(() => _tasks.remove(t));
                        await attempt(context, () => Rows.instance.delete('tasks', {'id': t['id']}));
                      },
                      child: CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        activeColor: c,
                        value: _isDone(t),
                        onChanged: (_) => _toggle(t),
                        title: Text('${t['title']}',
                            style: TextStyle(
                              color: _isDone(t) ? p.muted : p.text,
                              decoration: _isDone(t) ? TextDecoration.lineThrough : null,
                            )),
                        subtitle: t['due_date'] == null ? null : Text(longDate(t['due_date'] as String), style: TextStyle(color: p.muted, fontSize: 12)),
                      ),
                    ),
                ]),
              ),
              if (_tasks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Center(child: Text('Swipe a step left to delete it', style: TextStyle(color: p.muted, fontSize: 12))),
                ),
            ]),
    );
  }
}
