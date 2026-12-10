import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../goals/goals_screen.dart';
import '../notes/notes_screen.dart';
import '../projects/projects_screen.dart';
import '../quicklog/parse.dart';
import '../quicklog/quicklog_save.dart';
import 'capture_parse.dart';

/// Search everything and capture anything, from one box (the website's
/// Ctrl/Cmd+K). Typing a sentence shows where it would be filed; tapping
/// a result opens it.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _Hit {
  _Hit(this.kind, this.title, this.sub, this.open);
  final String kind, title;
  final String? sub;
  final VoidCallback open;
}

class _CaptureScreenState extends State<CaptureScreen> {
  final _c = TextEditingController();
  Timer? _debounce;
  List<_Hit> _hits = [];
  bool _searching = false;
  bool _saving = false;
  CaptureContext _ctx = CaptureContext(today: todayIso());
  String _currency = 'INR';

  @override
  void initState() {
    super.initState();
    _loadContext();
  }

  Future<void> _loadContext() async {
    try {
      final r = await Future.wait([Api.instance.habits(), Rows.instance.list('projects', eq: {'status': 'active'}), Api.instance.profile()]);
      if (!mounted) return;
      final habits = r[0] as List;
      setState(() {
        _ctx = CaptureContext(
          today: todayIso(),
          habits: [for (final h in habits) HabitRef(h.id, h.name, h.kind)],
          projects: [for (final p in r[1] as List<Map<String, dynamic>>) ('${p['id']}', '${p['name']}')],
        );
        _currency = (r[2] as dynamic).currency as String;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _c.dispose();
    super.dispose();
  }

  String _clean(String q) {
    final s = q.replaceAll(RegExp(r'''[%_,()*\\:."']'''), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return s.length > 60 ? s.substring(0, 60) : s;
  }

  void _changed(String v) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(v));
  }

  Future<void> _search(String raw) async {
    final q = _clean(raw);
    if (q.length < 2) return setState(() => _hits = []);
    setState(() => _searching = true);
    try {
      final rows = Rows.instance;
      final r = await Future.wait([
        rows.search('projects', ['name'], q, limit: 5),
        rows.search('notes', ['title', 'body'], q, order: 'updated_at'),
        rows.search('tasks', ['title'], q, order: 'created_at', eq: {'deleted_at': null}),
        rows.search('goals', ['title'], q, limit: 3),
        rows.search('habits', ['name'], q, limit: 3),
      ]);
      if (!mounted || _clean(_c.text) != q) return;
      String snip(Object? s) {
        final t = '${s ?? ''}'.replaceAll(RegExp(r'\s+'), ' ');
        return t.length > 70 ? t.substring(0, 70) : t;
      }

      void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
      void tab(String t) {
        Navigator.pop(context);
        tabRequest.value = t;
      }

      setState(() {
        _hits = [
          for (final p in r[0]) _Hit('Project', '${p['emoji'] ?? '📁'} ${p['name']}', p['status'] == 'active' ? null : '${p['status']}', () => push(ProjectScreen(project: p))),
          for (final n in r[1])
            _Hit('Note', '${n['title'] ?? ''}'.isNotEmpty ? '${n['title']}' : (snip(n['body']).isNotEmpty ? snip(n['body']) : 'Checklist'), '${n['title'] ?? ''}'.isNotEmpty ? snip(n['body']) : (n['archived'] == true ? 'Archived' : null), () => push(const NotesScreen())),
          for (final t in r[2])
            _Hit('Task', '${t['title']}', t['status'] == 'completed' ? 'Done' : t['due_date'] != null ? 'Due ${t['due_date']}' : null, () {
              final pid = t['project_id'];
              final proj = pid == null ? null : r[0].where((p) => p['id'] == pid).firstOrNull;
              if (proj != null) return push(ProjectScreen(project: proj));
              tab('tasks');
            }),
          for (final g in r[3]) _Hit('Goal', '${g['title']}', null, () => push(const GoalsScreen())),
          for (final h in r[4]) _Hit('Habit', '${h['name']}', null, () => tab('habits')),
        ];
      });
    } catch (_) {}
    if (mounted) setState(() => _searching = false);
  }

  Future<void> _save(Capture c) async {
    setState(() => _saving = true);
    String? done;
    try {
      switch (c) {
        case TaskCapture():
          await Rows.instance.insert('tasks', {
            'title': c.title,
            'due_date': c.dueDate,
            'due_time': c.dueTime,
            'priority': c.priority,
            'repeat': c.repeat,
            'tags': c.tags,
            'project_id': c.projectId,
          });
          done = c.projectId != null ? 'Added to the project' : c.dueDate != null ? 'Task added' : 'Added to your inbox';
        case NoteCapture():
          await Rows.instance.insert('notes', {'title': c.title, 'body': c.body, 'labels': c.labels});
          done = 'Note saved';
        case MoneyCapture():
          final accounts = await Api.instance.accounts();
          final open = accounts;
          if (open.isEmpty) throw StateError('Add an account under Money first');
          await Rows.instance.insert('transactions', {
            'type': c.type,
            'amount': (c.amount * 100).round() / 100,
            'occurred_on': c.date,
            'account_id': open.first.id,
            'category': c.category,
            'description': c.description.isEmpty ? null : c.description,
            'tags': c.tags,
          });
          done = c.type == 'expense' ? 'Spend saved' : 'Income saved';
        case LogCapture():
          done = await saveQuickLog(c.items);
      }
    } on StateError catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, "Couldn't save. Please try again.");
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (done != null) {
      toast(context, done);
      _c.clear();
      setState(() => _hits = []);
    }
  }

  IconData _icon(String kind) => switch (kind) {
        'Project' => Icons.folder_outlined,
        'Note' => Icons.sticky_note_2_outlined,
        'Task' => Icons.task_alt,
        'Goal' => Icons.flag_outlined,
        _ => Icons.check_circle_outline,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final q = _c.text;
    final capture = parseCapture(q, _ctx);
    return AreaPage(
      title: 'Search and capture',
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 48), children: [
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: TextField(
            controller: _c,
            autofocus: true,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            onChanged: _changed,
            onSubmitted: (_) => capture == null || _saving ? null : _save(capture),
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              icon: Icon(Icons.search, color: p.muted),
              hintText: 'Search, or type anything to capture it',
              suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() {
                _c.clear();
                _hits = [];
              })),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (capture != null)
          GlassCard(
            onTap: _saving ? null : () => _save(capture),
            child: Row(children: [
              GradientIcon(switch (capture) { TaskCapture(dueDate: null) => '📥', TaskCapture() => '📅', MoneyCapture(type: 'expense') => '💸', MoneyCapture() => '💰', NoteCapture() => '📝', LogCapture() => '⚡' }, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Capture', style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                  const SizedBox(height: 2),
                  Text(describeCapture(capture, (n) => formatMoney(n, _currency), _ctx.today), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                ]),
              ),
              _saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.keyboard_return, color: p.muted),
            ]),
          ),
        if (_hits.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              for (final h in _hits)
                ListTile(
                  leading: Icon(_icon(h.kind), color: p.accent),
                  title: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
                  subtitle: h.sub == null ? null : Text(h.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12)),
                  trailing: Pill(h.kind, color: p.accent2),
                  onTap: h.open,
                ),
            ]),
          ),
        ] else if (_clean(q).length >= 2 && !_searching && capture == null)
          Padding(padding: const EdgeInsets.all(12), child: Text('Nothing in your notes, projects or tasks matches “${q.trim()}”.', style: TextStyle(color: p.muted))),
        if (q.isEmpty) ...[
          const SizedBox(height: 4),
          GlassCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardTitle('Try typing'),
              for (final (e, s) in const [
                ('📅', 'Submit report tomorrow 5pm !high'),
                ('💸', 'Spend 450 coffee #food'),
                ('📝', 'note: gift ideas for Riya #ideas'),
                ('⚡', 'ran 5k, slept 7h, mood 4'),
                ('📥', 'Call the bank'),
              ])
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    _c.text = s;
                    _changed(s);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(children: [Text(e), const SizedBox(width: 10), Expanded(child: Text(s, style: TextStyle(color: p.text)))]),
                  ),
                ),
              const SizedBox(height: 6),
              Text('Tags (#food) pick a category or a project; !high sets priority; dates like “fri” or “12 dec” and times like “5pm” schedule a task.', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
        ],
      ]),
    );
  }
}
