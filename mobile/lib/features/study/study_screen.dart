import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'exam_templates.dart';
import 'study_lock.dart';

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
    final picked = await showModalBottomSheet<String>(context: context, isScrollControlled: true, builder: (_) => const _TemplatePicker());
    if (picked == null || !mounted) return;
    if (picked == 'custom') return _customExam();
    final t = examTemplates.firstWhere((x) => x.key == picked);
    final date = await showDatePicker(
      context: context,
      helpText: 'Exam date (optional)',
      cancelText: 'Skip',
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 3 * 365)),
    );
    if (!mounted) return;
    final subjects = [for (final s in t.subjects) {'name': s.name, 'chapters': s.chapters}];
    final ok = await attempt(context, () => Rows.instance.rpc('create_exam', {'p_name': t.name, 'p_template': t.key, 'p_date': date == null ? null : isoDate(date), 'p_subjects': subjects}), done: 'Added ${t.name}');
    if (ok) reload();
  }

  Future<void> _customExam() async {
    final v = await showFormSheet(context, title: 'Your own exam', fields: const [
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
    final started = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => StartStudySheet(exams: _exams, chapters: _chapters));
    if (started == null || !mounted) return;
    await openStudyLock(context, started);
    reload();
  }

  Future<void> _resume(Map<String, dynamic> s) async {
    await openStudyLock(context, s);
    reload();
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
                  _RunningCard(session: running, onStop: () => _resume(running))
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
        const Text('Studying · app locked', style: TextStyle(color: Colors.white70, fontSize: 13)),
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
          child: FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF3B5BDB)), onPressed: onStop, child: const Text('Back to session')),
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

class _TemplatePicker extends StatelessWidget {
  const _TemplatePicker();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget tile(String emoji, String name, String blurb, String key, {bool dashed = false}) => GlassCard(
          padding: const EdgeInsets.all(12),
          onTap: () => Navigator.pop(context, key),
          child: Row(children: [
            Text(emoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                Text(blurb, style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
            ),
          ]),
        );
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (_, controller) => ListView(controller: controller, padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        Text('Add an exam', style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w700)),
        Text('Start from a syllabus and edit it any time.', style: TextStyle(color: p.muted, fontSize: 13)),
        const SizedBox(height: 12),
        for (final t in examTemplates) Padding(padding: const EdgeInsets.only(bottom: 8), child: tile(t.emoji, t.name, t.blurb, t.key)),
        tile('✍️', 'Your own exam', 'Type your subjects and chapters', 'custom'),
      ]),
    );
  }
}

/// Pick what to study, for how long and in what rhythm, then lock the app.
class StartStudySheet extends StatefulWidget {
  const StartStudySheet({super.key, required this.exams, required this.chapters, this.presetChapter});
  final List<Map<String, dynamic>> exams;
  final Map<String, List<Map<String, dynamic>>> chapters;
  final String? presetChapter;
  @override
  State<StartStudySheet> createState() => _StartStudySheetState();
}

class _StartStudySheetState extends State<StartStudySheet> {
  static const _lengths = [25, 50, 90, 120, 180];
  static const _rhythms = [(label: 'No breaks', work: null, brk: null), (label: '25 + 5', work: 25, brk: 5), (label: '50 + 10', work: 50, brk: 10), (label: '90 + 15', work: 90, brk: 15)];
  String? _exam, _subject, _chapter;
  List<Map<String, dynamic>> _subjects = [];
  final _intent = TextEditingController();
  final _custom = TextEditingController();
  int _length = 120, _rhythm = 2;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final all = widget.chapters.values.expand((x) => x);
    final preset = all.where((c) => c['id'] == widget.presetChapter).firstOrNull;
    _exam = preset?['exam_id'] as String? ?? widget.exams.firstOrNull?['id'] as String?;
    _subject = preset?['subject_id'] as String?;
    _chapter = preset?['id'] as String?;
    _loadSubjects();
  }

  Future<void> _loadSubjects() async {
    if (_exam == null) return setState(() => _subjects = []);
    try {
      final r = await Rows.instance.list('exam_subjects', eq: {'exam_id': _exam}, order: 'sort_order');
      if (mounted) setState(() => _subjects = r);
    } catch (_) {}
  }

  int get _minutes => _custom.text.isNotEmpty ? int.tryParse(_custom.text) ?? 0 : _length;

  Future<void> _go() async {
    final minutes = _minutes;
    if (minutes < 5 || minutes > 600) return toast(context, 'Pick between 5 and 600 minutes');
    final r = _rhythms[_rhythm];
    final breaks = r.work != null && minutes > r.work!;
    setState(() => _saving = true);
    Map<String, dynamic>? row;
    final ok = await attempt(context, () async {
      final open = await Api.instance.runningTimer();
      if (open != null) await Api.instance.stopTimer(open.id);
      final intent = _intent.text.trim();
      row = await Rows.instance.insert('study_sessions', {
        'planned_min': minutes,
        'work_min': breaks ? r.work : null,
        'break_min': breaks ? r.brk : null,
        'intent': intent.isEmpty ? null : (intent.length > 140 ? intent.substring(0, 140) : intent),
        'chapter_id': _chapter,
        'subject_id': _subject,
        'exam_id': _exam,
        'started_at': DateTime.now().toUtc().toIso8601String(),
        'status': 'running',
      });
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, row);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final chs = [for (final c in widget.chapters[_exam] ?? const <Map<String, dynamic>>[]) if (c['subject_id'] == _subject) c];
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(t, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)));
    DropdownButtonFormField<String?> drop(String hint, String? value, List<(String?, String)> items, ValueChanged<String?>? on) => DropdownButtonFormField<String?>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: hint, isDense: true),
          items: [for (final (v, l) in items) DropdownMenuItem(value: v, child: Text(l, overflow: TextOverflow.ellipsis))],
          onChanged: on,
        );
    final m = _minutes;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Extreme study', style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            if (widget.exams.isNotEmpty) ...[
              drop('Exam', _exam, [(null, 'No exam'), for (final e in widget.exams) (e['id'] as String, '${e['name']}')], (v) {
                setState(() {
                  _exam = v;
                  _subject = null;
                  _chapter = null;
                });
                _loadSubjects();
              }),
              const SizedBox(height: 8),
              drop('Subject', _subject, [(null, 'Any subject'), for (final s in _subjects) (s['id'] as String, '${s['name']}')], _exam == null ? null : (v) => setState(() {
                    _subject = v;
                    _chapter = null;
                  })),
              const SizedBox(height: 8),
              drop('Chapter', _chapter, [
                (null, 'Any chapter'),
                for (final c in chs) (c['id'] as String, '${c['weak'] == true ? '⚑ ' : ''}${c['name']} · ${stages[asNum(c['stage']).toInt()]}'),
              ], _subject == null ? null : (v) => setState(() => _chapter = v)),
            ],
            const SizedBox(height: 8),
            TextField(controller: _intent, maxLength: 140, decoration: const InputDecoration(labelText: 'What will you finish?', hintText: 'e.g. 30 PYQs of Kinematics')),
            label('How long'),
            Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final l in _lengths)
                ChoiceChip(
                  label: Text(l < 60 ? '$l min' : '${l ~/ 60 == l / 60 ? l ~/ 60 : l / 60} h'),
                  selected: _custom.text.isEmpty && _length == l,
                  showCheckmark: false,
                  onSelected: (_) => setState(() {
                    _length = l;
                    _custom.clear();
                  }),
                ),
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _custom,
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(isDense: true, counterText: '', hintText: 'Other (min)'),
                ),
              ),
            ]),
            label('Rhythm (focus + break, in minutes)'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (i, r) in _rhythms.indexed) ChoiceChip(label: Text(r.label), selected: _rhythm == i, showCheckmark: false, onSelected: (_) => setState(() => _rhythm = i)),
            ]),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF4F46E5), Color(0xFFDB2777)]),
                  boxShadow: [BoxShadow(color: const Color(0xFF6366F1).withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 6))],
                ),
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: _saving ? null : _go,
                  icon: const Icon(Icons.lock, size: 18),
                  label: Text(_saving ? 'Locking…' : 'Lock the app and study for ${m >= 60 && m % 60 == 0 ? '${m ~/ 60} h' : '$m min'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text('Everything else in the app is locked until the time is up. Leaving the app is counted, and giving up takes a 3-second hold.', style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
        ),
      ),
    );
  }
}
