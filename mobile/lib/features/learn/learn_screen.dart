import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';

/// Books, courses and skills.
class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});
  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 3,
        child: AreaPage(title: 'Learn', bottom: TabBar(tabs: [Tab(text: 'Books'), Tab(text: 'Courses'), Tab(text: 'Skills')]), body: TabBarView(children: [_Books(), _Courses(), _Skills()])),
      );
}

class _Books extends StatefulWidget {
  const _Books();
  @override
  State<_Books> createState() => _BooksState();
}

class _BooksState extends State<_Books> with Loader {
  List<Map<String, dynamic>> _books = [], _logs = [];

  @override
  Future<void> fetch() async {
    final r = await Future.wait([Rows.instance.list('books', order: 'created_at', ascending: false), Rows.instance.list('reading_logs', gteColumn: 'log_date', gteValue: '${todayIso().substring(0, 4)}-01-01')]);
    _books = r[0];
    _logs = r[1];
  }

  int get _streak {
    final days = {for (final l in _logs) l['log_date'] as String};
    var d = todayIso();
    if (!days.contains(d)) d = addDays(d, -1);
    var n = 0;
    while (days.contains(d)) {
      n++;
      d = addDays(d, -1);
    }
    return n;
  }

  Future<void> _edit([Map<String, dynamic>? b]) async {
    final v = await showFormSheet(context, title: b == null ? 'Add a book' : b['title'], initial: b ?? {'status': 'reading'}, fields: const [
      FormFieldSpec('title', 'Title', required: true),
      FormFieldSpec('author', 'Author'),
      FormFieldSpec('total_pages', 'Pages', kind: FieldKind.number, min: 1, max: 20000, decimals: false),
      FormFieldSpec('status', 'Status', kind: FieldKind.choice, options: {'want': 'Want to read', 'reading': 'Reading', 'finished': 'Finished', 'dropped': 'Dropped'}, required: true),
      FormFieldSpec('rating', 'Rating (1–5)', kind: FieldKind.number, min: 1, max: 5, decimals: false),
      FormFieldSpec('notes', 'Notes', kind: FieldKind.longText),
    ], onDelete: b == null ? null : () => Rows.instance.delete('books', {'id': b['id']}));
    if (v == null || !mounted) return reload();
    final t = todayIso();
    if (v['status'] == 'reading' && b?['started_on'] == null) v['started_on'] = t;
    if (v['status'] == 'finished' && b?['finished_on'] == null) {
      v['finished_on'] = t;
      if (v['total_pages'] != null) v['current_page'] = v['total_pages'];
    }
    if (await attempt(context, () => b == null ? Rows.instance.insert('books', {...v, 'current_page': v['current_page'] ?? 0}) : Rows.instance.update('books', {'id': b['id']}, v))) reload();
  }

  Future<void> _progress(Map<String, dynamic> b) async {
    final v = await showFormSheet(context, title: 'Where are you in ${b['title']}?', saveLabel: 'Update', initial: {'page': b['current_page']}, fields: [
      FormFieldSpec('page', 'Page', kind: FieldKind.number, required: true, min: 0, max: asNumOrNull(b['total_pages']) ?? 20000, decimals: false),
    ]);
    if (v == null || !mounted) return;
    final page = v['page'] as int, before = asNum(b['current_page']).toInt();
    final total = asNumOrNull(b['total_pages']);
    final finished = total != null && page >= total;
    final ok = await attempt(context, () async {
      await Rows.instance.update('books', {'id': b['id']}, {'current_page': page, if (finished) 'status': 'finished', if (finished) 'finished_on': todayIso()});
      if (page > before) await Rows.instance.insert('reading_logs', {'book_id': b['id'], 'log_date': todayIso(), 'pages': (page - before).clamp(1, 5000)});
    }, done: finished ? '📚 Finished! Rate it?' : page > before ? '+${page - before} pages' : null);
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final reading = _books.where((b) => b['status'] == 'reading').toList();
    final want = _books.where((b) => b['status'] == 'want').toList();
    final done = _books.where((b) => b['status'] == 'finished').toList();
    final pagesYear = _logs.fold<num>(0, (s, l) => s + asNum(l['pages']));
    final weekPages = _logs.where((l) => (l['log_date'] as String).compareTo(addDays(todayIso(), -6)) >= 0).fold<num>(0, (s, l) => s + asNum(l['pages']));
    return Stack(children: [
      RefreshIndicator(
        onRefresh: reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          GlassCard(
            child: Row(children: [
              Expanded(child: Stat(label: 'Pages this year', value: '${pagesYear.round()}')),
              Expanded(child: Stat(label: 'Reading streak', value: '🔥 $_streak')),
              Expanded(child: Stat(label: 'Finished', value: '${done.length}')),
            ]),
          ),
          const SizedBox(height: 12),
          if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
          if (!loading && _books.isEmpty) const EmptyState(emoji: '📚', title: 'What are you reading?', hint: 'Add a book and type the page you’re on. Pages and streaks are counted for you.'),
          for (final b in reading)
            () {
              final total = asNumOrNull(b['total_pages']), cur = asNum(b['current_page']);
              final pace = weekPages / 7;
              final left = total == null || pace <= 0 ? null : ((total - cur) / pace).ceil();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  onTap: () => _progress(b),
                  onLongPress: () => _edit(b),
                  child: Row(children: [
                    Container(
                      width: 48,
                      height: 68,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), gradient: LinearGradient(colors: [p.accent, p.accent2], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                      child: Text((b['title'] as String).characters.first, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(b['title'], style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
                        if (b['author'] != null) Text(b['author'], style: TextStyle(color: p.muted, fontSize: 12)),
                        const SizedBox(height: 8),
                        if (total != null) Bar(cur / total),
                        const SizedBox(height: 4),
                        Text(total == null ? 'Page ${cur.round()}' : 'Page ${cur.round()} of ${total.round()}${left != null ? ' · ~$left days left' : ''}', style: TextStyle(color: p.muted, fontSize: 12)),
                      ]),
                    ),
                  ]),
                ),
              );
            }(),
          if (want.isNotEmpty) _list(p, 'Want to read', want),
          if (done.isNotEmpty) _list(p, 'Finished', done),
        ]),
      ),
      Positioned(right: 16, bottom: 16, child: AddFab(onPressed: _edit)),
    ]);
  }

  Widget _list(Palette p, String title, List<Map<String, dynamic>> books) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 10),
        child: GlassCard(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: CardTitle(title)),
            for (final b in books)
              ListTile(
                dense: true,
                onTap: () => _edit(b),
                title: Text(b['title'], style: TextStyle(color: p.text)),
                subtitle: b['author'] == null ? null : Text(b['author'], style: TextStyle(color: p.muted)),
                trailing: b['rating'] != null ? Text('★' * (b['rating'] as int), style: const TextStyle(color: Color(0xFFF59E0B))) : null,
              ),
          ]),
        ),
      );
}

class _Courses extends StatefulWidget {
  const _Courses();
  @override
  State<_Courses> createState() => _CoursesState();
}

class _CoursesState extends State<_Courses> with Loader {
  List<Map<String, dynamic>> _items = [];
  @override
  Future<void> fetch() async => _items = await Rows.instance.list('courses', order: 'created_at', ascending: false);

  Future<void> _edit([Map<String, dynamic>? c]) async {
    final v = await showFormSheet(context, title: c == null ? 'Add a course' : c['title'], initial: c ?? {'status': 'active'}, fields: const [
      FormFieldSpec('title', 'Course', required: true),
      FormFieldSpec('provider', 'Where', hint: 'Udemy, Coursera'),
      FormFieldSpec('total_lessons', 'Lessons', kind: FieldKind.number, min: 1, max: 2000, decimals: false),
      FormFieldSpec('done_lessons', 'Done so far', kind: FieldKind.number, min: 0, max: 2000, decimals: false),
      FormFieldSpec('target_date', 'Finish by', kind: FieldKind.date),
      FormFieldSpec('status', 'Status', kind: FieldKind.choice, options: {'active': 'Doing it', 'finished': 'Finished', 'dropped': 'Dropped'}, required: true),
    ], onDelete: c == null ? null : () => Rows.instance.delete('courses', {'id': c['id']}));
    if (v == null || !mounted) return reload();
    v['done_lessons'] ??= 0;
    if (v['status'] == 'finished') v['finished_on'] ??= todayIso();
    if (await attempt(context, () => c == null ? Rows.instance.insert('courses', v) : Rows.instance.update('courses', {'id': c['id']}, v))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Stack(children: [
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
        if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
        if (!loading && _items.isEmpty) const EmptyState(emoji: '🎓', title: 'Track a course', hint: 'Tick off lessons as you go.'),
        for (final c in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassCard(
              onTap: () => _edit(c),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(c['title'], style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
                  if (c['status'] == 'active' && c['total_lessons'] != null && asNum(c['done_lessons']) < asNum(c['total_lessons']))
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 34)),
                      onPressed: () async {
                        final n = asNum(c['done_lessons']) + 1;
                        final fin = n >= asNum(c['total_lessons']);
                        if (await attempt(context, () => Rows.instance.update('courses', {'id': c['id']}, {'done_lessons': n, if (fin) 'status': 'finished', if (fin) 'finished_on': todayIso()}), done: fin ? '🎓 Course finished!' : null)) reload();
                      },
                      child: const Text('+1 lesson'),
                    ),
                ]),
                Text([if (c['provider'] != null) c['provider'], if (c['total_lessons'] != null) '${c['done_lessons']} of ${c['total_lessons']} lessons', if (c['status'] != 'active') c['status']].join(' · '), style: TextStyle(color: p.muted, fontSize: 12)),
                if (c['total_lessons'] != null) ...[const SizedBox(height: 8), Bar(asNum(c['done_lessons']) / asNum(c['total_lessons']))],
              ]),
            ),
          ),
      ]),
      Positioned(right: 16, bottom: 16, child: AddFab(onPressed: _edit)),
    ]);
  }
}

class _Skills extends StatefulWidget {
  const _Skills();
  @override
  State<_Skills> createState() => _SkillsState();
}

class _SkillsState extends State<_Skills> with Loader {
  List<Map<String, dynamic>> _skills = [], _practice = [];
  @override
  Future<void> fetch() async {
    final r = await Future.wait([Rows.instance.list('skills', eq: {'archived': false}, order: 'created_at'), Rows.instance.list('skill_practice', gteColumn: 'practiced_on', gteValue: addDays(todayIso(), -29))]);
    _skills = r[0];
    _practice = r[1];
  }

  Future<void> _edit([Map<String, dynamic>? s]) async {
    final v = await showFormSheet(context, title: s == null ? 'Add a skill' : s['name'], initial: s ?? {'level': 1}, fields: const [
      FormFieldSpec('name', 'Skill', required: true, hint: 'Guitar'),
      FormFieldSpec('level', 'Level now (1–10)', kind: FieldKind.number, required: true, min: 1, max: 10, decimals: false),
      FormFieldSpec('target_level', 'Aiming for (1–10)', kind: FieldKind.number, min: 1, max: 10, decimals: false),
      FormFieldSpec('note', 'Note', kind: FieldKind.longText),
    ], onDelete: s == null ? null : () => Rows.instance.update('skills', {'id': s['id']}, {'archived': true}));
    if (v == null || !mounted) return reload();
    if (await attempt(context, () => s == null ? Rows.instance.insert('skills', v) : Rows.instance.update('skills', {'id': s['id']}, v))) reload();
  }

  Future<void> _practise(Map<String, dynamic> s) async {
    final v = await showFormSheet(context, title: 'Practised ${s['name']}', saveLabel: 'Log it', initial: {'minutes': 20}, fields: const [
      FormFieldSpec('minutes', 'Minutes', kind: FieldKind.number, required: true, min: 1, max: 1440, decimals: false),
      FormFieldSpec('note', 'What you worked on'),
    ]);
    if (v == null || !mounted) return;
    if (await attempt(context, () => Rows.instance.insert('skill_practice', {...v, 'skill_id': s['id'], 'practiced_on': todayIso()}), done: 'Logged ${v['minutes']} min')) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Stack(children: [
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
        if (loading) Padding(padding: const EdgeInsets.only(top: 48), child: waiting),
        if (!loading && _skills.isEmpty) const EmptyState(emoji: '🎸', title: 'Getting better at something?', hint: 'Rate yourself 1 to 10 and log practice time.'),
        for (final s in _skills)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassCard(
              onTap: () => _edit(s),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(s['name'], style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
                  TextButton.icon(onPressed: () => _practise(s), icon: const Icon(Icons.timer_outlined, size: 16), label: const Text('Practised')),
                ]),
                Row(children: [
                  for (var i = 1; i <= 10; i++)
                    Expanded(
                      child: Container(
                        height: 8,
                        margin: const EdgeInsets.only(right: 3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: i <= asNum(s['level']) ? p.accent : i <= asNum(s['target_level'] ?? 0) ? p.accent.withValues(alpha: 0.25) : p.surface2,
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 6),
                Text('Level ${s['level']}${s['target_level'] != null ? ' → ${s['target_level']}' : ''} · ${_practice.where((x) => x['skill_id'] == s['id']).fold<num>(0, (a, x) => a + asNum(x['minutes']))} min in 30 days', style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
            ),
          ),
      ]),
      Positioned(right: 16, bottom: 16, child: AddFab(onPressed: _edit)),
    ]);
  }
}
