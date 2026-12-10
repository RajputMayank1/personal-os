import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';

const stages = ['To do', 'Studied', 'Practised', 'Revised'];

/// How far through a list of chapters you are: each of studied, practised and
/// revised counts a third (same as the web app).
double studyProgress(List<Map<String, dynamic>> chapters) =>
    chapters.isEmpty ? 0 : chapters.fold<num>(0, (s, c) => s + asNum(c['stage'])) / (chapters.length * 3);

/// Steps left per day to finish in time, or null without a future date.
double? stepsPerDay(List<Map<String, dynamic>> chapters, String? examDate, String today) {
  if (examDate == null) return null;
  final days = parseIso(examDate).difference(parseIso(today)).inDays;
  if (days <= 0) return null;
  return chapters.fold<num>(0, (s, c) => s + 3 - asNum(c['stage'])) / days;
}

/// Parses "Physics: Motion, Waves" lines into create_exam's subjects.
List<Map<String, dynamic>> parseSubjects(String text) => [
      for (final line in text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty))
        {
          'name': line.split(':').first.trim(),
          'chapters': line.contains(':') ? line.substring(line.indexOf(':') + 1).split(',').map((c) => c.trim()).where((c) => c.isNotEmpty).toList() : <String>[],
        },
    ];

/// Exams with a chapter tracker, and study sessions.
class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key});

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> with Loader {
  List<Map<String, dynamic>> _exams = [];
  Map<String, List<Map<String, dynamic>>> _chapters = {};
  List<Map<String, dynamic>> _sessions = [];
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Future<void> fetch() async {
    final since = DateTime.now().toUtc().subtract(const Duration(days: 7)).toIso8601String();
    final r = await Future.wait([
      Rows.instance.list('exams', eq: {'archived': false}, order: 'exam_date'),
      Rows.instance.list('exam_chapters'),
      Rows.instance.list('study_sessions', gteColumn: 'started_at', gteValue: since, order: 'started_at', ascending: false),
    ]);
    _exams = r[0];
    _chapters = {};
    for (final c in r[1]) {
      (_chapters[c['exam_id'] as String] ??= []).add(c);
    }
    _sessions = r[2];
  }

  Map<String, dynamic>? get _running => _sessions.where((s) => s['status'] == 'running').firstOrNull;

  Future<void> _newExam() async {
    final v = await showFormSheet(context, title: 'New exam', fields: const [
      FormFieldSpec('name', 'Exam', required: true, hint: 'Boards, JEE, semester finals…'),
      FormFieldSpec('date', 'Date', kind: FieldKind.date),
      FormFieldSpec('subjects', 'Subjects and chapters', kind: FieldKind.longText, required: true, hint: 'One subject per line:\nPhysics: Motion, Waves, Optics\nMaths: Algebra, Calculus'),
    ]);
    if (v == null || !mounted) return;
    final subjects = parseSubjects(v['subjects'] as String);
    final ok = await attempt(context, () => Rows.instance.rpc('create_exam', {'p_name': v['name'], 'p_template': null, 'p_date': v['date'], 'p_subjects': subjects}));
    if (ok) reload();
  }

  Future<void> _start() async {
    final v = await showFormSheet(context, title: 'Study session', saveLabel: 'Start', fields: const [
      FormFieldSpec('intent', 'What will you cover?', hint: 'Waves: finish the numericals'),
      FormFieldSpec('planned_min', 'For', kind: FieldKind.choice, options: {'25': '25 min', '50': '50 min', '90': '90 min', '120': '2 hours'}),
    ], initial: {'planned_min': '50'});
    if (v == null || !mounted) return;
    final ok = await attempt(context, () => Rows.instance.insert('study_sessions', {
          'intent': v['intent'],
          'planned_min': int.parse(v['planned_min'] as String),
          'started_at': DateTime.now().toUtc().toIso8601String(),
          'status': 'running',
        }));
    if (ok) reload();
  }

  Future<void> _stop(Map<String, dynamic> s) async {
    final mins = DateTime.now().toUtc().difference(DateTime.parse(s['started_at'] as String)).inMinutes.clamp(0, 600);
    final planned = asNum(s['planned_min']);
    final ok = await attempt(
      context,
      () => Rows.instance.update('study_sessions', {'id': s['id']}, {
        'ended_at': DateTime.now().toUtc().toIso8601String(),
        'status': mins >= planned ? 'done' : 'early',
        'focus_min': mins,
        'goal_met': mins >= planned,
      }),
      done: 'Logged $mins min of study',
    );
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = todayIso();
    final running = _running;
    final week = _sessions.fold<num>(0, (s, x) => s + asNum(x['focus_min']));
    return AreaPage(
      title: 'Study',
      fab: AddFab(onPressed: _newExam, label: 'Exam'),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
                if (running != null)
                  _RunningCard(session: running, onStop: () => _stop(running))
                else
                  GlassCard(
                    child: Row(children: [
                      const GradientIcon('⏳', size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${(week / 60).toStringAsFixed(1)} h this week', style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 16)),
                          Text('${_sessions.length} sessions in the last 7 days', style: TextStyle(color: p.muted, fontSize: 12)),
                        ]),
                      ),
                      FilledButton(onPressed: _start, child: const Text('Study')),
                    ]),
                  ),
                const SizedBox(height: 12),
                if (_exams.isEmpty)
                  EmptyState(
                    emoji: '📚',
                    title: 'Track every chapter to exam day',
                    hint: 'Add your exam with its subjects and chapters. Tap a chapter as you study, practise and revise it.',
                    action: FilledButton(onPressed: _newExam, child: const Text('Add an exam')),
                  ),
                for (final e in _exams) ...[
                  _ExamCard(exam: e, chapters: _chapters[e['id']] ?? const [], today: t, onChanged: reload),
                  const SizedBox(height: 10),
                ],
              ]),
            ),
    );
  }
}

class _RunningCard extends StatelessWidget {
  const _RunningCard({required this.session, required this.onStop});
  final Map<String, dynamic> session;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final mins = DateTime.now().toUtc().difference(DateTime.parse(session['started_at'] as String)).inMinutes;
    final planned = asNum(session['planned_min']).toInt();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xFF7048E8), Color(0xFF3B5BDB)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: [BoxShadow(color: p.accent2.withValues(alpha: 0.3), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Studying', style: TextStyle(color: Colors.white70, fontSize: 13)),
        Text('$mins of $planned min', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
        if (session['intent'] != null) Text('${session['intent']}', style: const TextStyle(color: Colors.white)),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: (mins / planned).clamp(0, 1).toDouble(), minHeight: 6, backgroundColor: Colors.white24, color: Colors.white),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF3B5BDB)), onPressed: onStop, child: const Text('Finish')),
        ),
      ]),
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.exam, required this.chapters, required this.today, required this.onChanged});
  final Map<String, dynamic> exam;
  final List<Map<String, dynamic>> chapters;
  final String today;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final date = exam['exam_date'] as String?;
    final days = date == null ? null : parseIso(date).difference(parseIso(today)).inDays;
    final prog = studyProgress(chapters);
    final perDay = stepsPerDay(chapters, date, today);
    final weak = chapters.where((c) => c['weak'] == true).length;
    return GlassCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExamScreen(exam: exam))).then((_) => onChanged()),
      child: Row(children: [
        SizedBox(
          width: 62,
          height: 62,
          child: Stack(alignment: Alignment.center, children: [
            CircularProgressIndicator(value: prog, strokeWidth: 6, backgroundColor: p.surface2, color: prog >= 1 ? p.good : p.accent, strokeCap: StrokeCap.round),
            Text('${(prog * 100).round()}%', style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 13)),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${exam['name']}', style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 16)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [
              if (days != null) Pill(days < 0 ? 'Done' : days == 0 ? 'Today' : '$days days to go', color: days <= 14 ? p.warn : p.accent),
              Pill('${chapters.where((c) => asNum(c['stage']) == 3).length}/${chapters.length} revised', color: p.good),
              if (weak > 0) Pill('$weak weak', color: p.bad),
            ]),
            if (perDay != null) ...[
              const SizedBox(height: 6),
              Text('About ${perDay.toStringAsFixed(perDay < 10 ? 1 : 0)} steps a day to finish in time', style: TextStyle(color: p.muted, fontSize: 12)),
            ],
          ]),
        ),
        Icon(Icons.chevron_right, color: p.muted),
      ]),
    );
  }
}

/// One exam: subjects with chapters you tap through the stages.
class ExamScreen extends StatefulWidget {
  const ExamScreen({super.key, required this.exam});
  final Map<String, dynamic> exam;

  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> with Loader {
  List<Map<String, dynamic>> _subjects = [];
  List<Map<String, dynamic>> _chapters = [];

  String get _id => widget.exam['id'] as String;

  @override
  Future<void> fetch() async {
    final r = await Future.wait([
      Rows.instance.list('exam_subjects', eq: {'exam_id': _id}, order: 'sort_order'),
      Rows.instance.list('exam_chapters', eq: {'exam_id': _id}, order: 'sort_order'),
    ]);
    _subjects = r[0];
    _chapters = r[1];
  }

  Future<void> _cycle(Map<String, dynamic> c) async {
    final stage = asNum(c['stage']).toInt();
    final next = stage == 3 ? 3 : stage + 1;
    final values = {'stage': next, if (stage == 3) 'revisions': asNum(c['revisions']) + 1, 'updated_at': DateTime.now().toUtc().toIso8601String()};
    setState(() => c.addAll(values));
    await attempt(context, () => Rows.instance.update('exam_chapters', {'id': c['id']}, values), done: stage == 3 ? 'Revised again' : stages[next]);
  }

  Future<void> _menu(Map<String, dynamic> c) async {
    final p = context.pal;
    final a = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w700))),
          for (var i = 0; i < 4; i++) ListTile(leading: Icon(i == asNum(c['stage']) ? Icons.radio_button_checked : Icons.radio_button_off, color: p.accent), title: Text(stages[i]), onTap: () => Navigator.pop(context, '$i')),
          ListTile(leading: Icon(Icons.flag_outlined, color: p.bad), title: Text(c['weak'] == true ? 'Not weak any more' : 'Mark as weak'), onTap: () => Navigator.pop(context, 'weak')),
        ]),
      ),
    );
    if (a == null || !mounted) return;
    final values = a == 'weak' ? {'weak': c['weak'] != true} : {'stage': int.parse(a)};
    setState(() => c.addAll(values));
    await attempt(context, () => Rows.instance.update('exam_chapters', {'id': c['id']}, values));
  }

  Future<void> _addChapter(String subjectId) async {
    final v = await showFormSheet(context, title: 'Add chapters', fields: const [FormFieldSpec('names', 'Chapters', required: true, hint: 'Comma separated')]);
    if (v == null || !mounted) return;
    final names = (v['names'] as String).split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final base = _chapters.where((c) => c['subject_id'] == subjectId).length;
    await attempt(context, () async {
      for (var i = 0; i < names.length; i++) {
        await Rows.instance.insert('exam_chapters', {'exam_id': _id, 'subject_id': subjectId, 'name': names[i], 'sort_order': base + i, 'stage': 0, 'revisions': 0, 'weak': false});
      }
    });
    reload();
  }

  Future<void> _archive() async {
    final ok = await attempt(context, () => Rows.instance.update('exams', {'id': _id}, {'archived': true}), done: 'Exam archived');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final colors = [p.muted, p.accent, p.warn, p.good];
    return AreaPage(
      title: '${widget.exam['name']}',
      actions: [
        PopupMenuButton<String>(onSelected: (_) => _archive(), itemBuilder: (_) => const [PopupMenuItem(value: 'archive', child: Text('Archive exam'))]),
      ],
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 60), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text('Tap a chapter to move it on: to do → studied → practised → revised. Hold for more.', style: TextStyle(color: p.muted, fontSize: 12)),
              ),
              for (final s in _subjects) ...[
                Builder(builder: (context) {
                  final ch = _chapters.where((c) => c['subject_id'] == s['id']).toList();
                  final prog = studyProgress(ch);
                  return GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('${s['name']}', style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 16))),
                        Text('${(prog * 100).round()}%', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
                      ]),
                      const SizedBox(height: 8),
                      Bar(prog, height: 6),
                      const SizedBox(height: 10),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final c in ch)
                          GestureDetector(
                            onTap: () => _cycle(c),
                            onLongPress: () => _menu(c),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: colors[asNum(c['stage']).toInt()].withValues(alpha: asNum(c['stage']) == 0 ? 0.08 : 0.16),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: c['weak'] == true ? p.bad : colors[asNum(c['stage']).toInt()].withValues(alpha: 0.35)),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                                Text('${c['name']}', style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 13)),
                                Text(
                                  '${stages[asNum(c['stage']).toInt()]}${asNum(c['revisions']) > 0 ? ' ×${asNum(c['revisions']) + 1}' : ''}${c['weak'] == true ? ' · weak' : ''}',
                                  style: TextStyle(color: colors[asNum(c['stage']).toInt()], fontSize: 11, fontWeight: FontWeight.w600),
                                ),
                              ]),
                            ),
                          ),
                        ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('Chapter'), onPressed: () => _addChapter(s['id'] as String)),
                      ]),
                    ]),
                  );
                }),
                const SizedBox(height: 10),
              ],
            ]),
    );
  }
}
