import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/dates.dart';
import '../../core/reminders.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'sound.dart';

const studyStageLabels = ['Not started', 'Studied', 'Practised', 'Revised'];

/// Where a session is at [elapsed] seconds: focusing or on a break, with
/// seconds left in this part and in the whole session.
typedef Phase = ({String kind, int round, int rounds, double left, double totalLeft});

Phase phaseAt(double elapsed, int plannedMin, int? workMin, int? breakMin) {
  final total = plannedMin * 60.0;
  final totalLeft = math.max(0.0, total - elapsed);
  if (totalLeft <= 0) return (kind: 'done', round: 0, rounds: 0, left: 0, totalLeft: 0);
  if (workMin == null || breakMin == null || workMin == 0 || breakMin == 0) return (kind: 'focus', round: 1, rounds: 1, left: totalLeft, totalLeft: totalLeft);
  final work = workMin * 60.0, cycle = work + breakMin * 60;
  final rounds = (total / cycle).ceil();
  final round = (elapsed / cycle).floor() + 1;
  final into = elapsed - (round - 1) * cycle;
  if (into < work) return (kind: 'focus', round: round, rounds: rounds, left: math.min(work - into, totalLeft), totalLeft: totalLeft);
  return (kind: 'break', round: round, rounds: rounds, left: math.min(cycle - into, totalLeft), totalLeft: totalLeft);
}

/// Minutes spent focusing (breaks left out) in the first [elapsedMin] minutes.
int focusMinutes(double elapsedMin, int plannedMin, int? workMin, int? breakMin) {
  final m = math.max(0.0, math.min(elapsedMin, plannedMin.toDouble()));
  if (workMin == null || breakMin == null || workMin == 0 || breakMin == 0) return m.floor();
  final cycle = workMin + breakMin;
  final full = (m / cycle).floor();
  return (full * workMin + math.min(m - full * cycle, workMin.toDouble())).floor();
}

/// "1:05:09" or "25:00".
String clockText(double sec) {
  final s = math.max(0, sec.ceil());
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

const _lines = [
  'One chapter at a time. Just this one.',
  "Your phone can wait. Your exam can't.",
  'Discomfort now is marks later.',
  "Read it like you'll have to teach it.",
  "Stuck? Write down exactly what you don't get.",
  'Small sessions, every day, beat one big night.',
  'You chose this time. Keep the promise.',
  'Close the loop: finish the question you started.',
];

class StudyInfo {
  StudyInfo({required this.title, this.examName, this.daysLeft, this.chapter});
  final String title;
  final String? examName;
  final int? daysLeft;
  final ({String id, String name, int stage})? chapter;

  static Future<StudyInfo> load(Map<String, dynamic> s) async {
    String? examName;
    int? daysLeft;
    ({String id, String name, int stage})? chapter;
    String? subject;
    try {
      if (s['exam_id'] != null) {
        final e = (await Rows.instance.list('exams', eq: {'id': s['exam_id']}, limit: 1)).firstOrNull;
        examName = e?['name'] as String?;
        if (e?['exam_date'] != null) daysLeft = parseIso('${e!['exam_date']}').difference(parseIso(todayIso())).inDays;
      }
      if (s['chapter_id'] != null) {
        final c = (await Rows.instance.list('exam_chapters', eq: {'id': s['chapter_id']}, limit: 1)).firstOrNull;
        if (c != null) chapter = (id: '${c['id']}', name: '${c['name']}', stage: asNum(c['stage']).toInt());
      } else if (s['subject_id'] != null) {
        subject = (await Rows.instance.list('exam_subjects', eq: {'id': s['subject_id']}, limit: 1)).firstOrNull?['name'] as String?;
      }
    } catch (_) {}
    return StudyInfo(title: chapter?.name ?? subject ?? (s['intent'] as String?) ?? 'Study session', examName: examName, daysLeft: daysLeft, chapter: chapter);
  }
}

/// Opens the lock screen for a running session; returns when it is over.
Future<void> openStudyLock(BuildContext context, Map<String, dynamic> session) async {
  final info = await StudyInfo.load(session);
  if (!context.mounted) return;
  await Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: true,
    pageBuilder: (_, _, _) => StudyLockScreen(session: session, info: info),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ));
}

/// The running study session, if any.
Future<Map<String, dynamic>?> runningStudy() async =>
    (await Rows.instance.list('study_sessions', eq: {'ended_at': null}, order: 'started_at', ascending: false, limit: 1)).firstOrNull;

/// Ends a session: "done" once the planned time is up, "early" if you gave up.
/// Focus time (breaks left out) goes to the time log as deep work, and the
/// chapter moves on if you say how far you got. Returns the message to show.
Future<String> finishStudy(Map<String, dynamic> s, {required bool early, int? rating, bool? goalMet, int? stage}) async {
  final start = DateTime.parse('${s['started_at']}').toUtc();
  final planned = asNum(s['planned_min']).toInt();
  final work = (s['work_min'] as num?)?.toInt(), brk = (s['break_min'] as num?)?.toInt();
  final plannedEnd = start.add(Duration(minutes: planned));
  final now = DateTime.now().toUtc();
  final timeUp = !now.isBefore(plannedEnd.subtract(const Duration(seconds: 5)));
  final end = now.isBefore(plannedEnd) ? now : plannedEnd;
  final focus = focusMinutes(end.difference(start).inSeconds / 60, planned, work, brk);
  final isEarly = early && !timeUp;
  await Rows.instance.update('study_sessions', {'id': s['id']}, {
    'ended_at': end.toIso8601String(),
    'status': isEarly ? 'early' : 'done',
    'focus_min': focus,
    'rating': rating,
    'goal_met': goalMet,
  });
  var label = (s['intent'] as String?) ?? 'Study';
  try {
    if (s['chapter_id'] != null) {
      final ch = (await Rows.instance.list('exam_chapters', eq: {'id': s['chapter_id']}, limit: 1)).firstOrNull;
      if (ch != null) {
        label = '${ch['name']}';
        if (stage != null) {
          final cur = asNum(ch['stage']).toInt();
          final again = stage == 3 && cur == 3;
          await Rows.instance.update('exam_chapters', {'id': ch['id']}, {
            'stage': math.max(cur, stage),
            'revisions': again ? math.min(99, asNum(ch['revisions']).toInt() + 1) : ch['revisions'],
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });
        }
      }
    } else if (s['subject_id'] != null) {
      final sub = (await Rows.instance.list('exam_subjects', eq: {'id': s['subject_id']}, limit: 1)).firstOrNull;
      if (sub != null) label = '${sub['name']}';
    }
    if (focus >= 1) {
      await Rows.instance.insert('time_entries', {
        'label': label.length > 60 ? label.substring(0, 60) : label,
        'started_at': start.toIso8601String(),
        'ended_at': start.add(Duration(minutes: focus)).toIso8601String(),
        'deep': true,
        'note': 'Extreme study session (breaks left out)',
      });
    }
  } catch (_) {}
  await Reminders.cancelStudy();
  return isEarly ? 'Ended early: $focus min of focus' : 'Session done: $focus min of focus';
}

/// Schedules the break, focus and done alerts for a session.
Future<void> scheduleStudyAlerts(Map<String, dynamic> s) async {
  final start = DateTime.parse('${s['started_at']}').toLocal();
  final planned = asNum(s['planned_min']).toInt();
  final work = (s['work_min'] as num?)?.toInt(), brk = (s['break_min'] as num?)?.toInt();
  final items = <(DateTime, String, String)>[];
  if (work != null && brk != null) {
    for (var t = 0; t < planned; t += work + brk) {
      if (t + work < planned) items.add((start.add(Duration(minutes: t + work)), 'Break time ☕', 'Stand up, drink water, rest your eyes.'));
      if (t + work + brk < planned) items.add((start.add(Duration(minutes: t + work + brk)), 'Back to focus 🎯', 'Your break is over.'));
    }
  }
  items.add((start.add(Duration(minutes: planned)), 'Study session done 🎉', 'Well done. Open the app to wrap up.'));
  await Reminders.studyAlerts(items);
}

/// Extreme study mode: the whole app is replaced by this screen until the
/// session ends. Counts the times you leave the app, keeps the screen on,
/// plays calm music or binaural beats, guides breathing on breaks, and makes
/// giving up a deliberate 3-second hold.
class StudyLockScreen extends StatefulWidget {
  const StudyLockScreen({super.key, required this.session, required this.info});
  final Map<String, dynamic> session;
  final StudyInfo info;
  @override
  State<StudyLockScreen> createState() => _StudyLockScreenState();
}

class _StudyLockScreenState extends State<StudyLockScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final Map<String, dynamic> s = widget.session;
  late final DateTime _start = DateTime.parse('${s['started_at']}').toUtc();
  late int _leaves = asNum(s['leaves']).toInt(), _distractions = asNum(s['distractions']).toInt();
  late final List<String> _parked = [if ((s['parked'] as String?)?.isNotEmpty ?? false) ...(s['parked'] as String).split('\n')];
  final _thought = TextEditingController();
  String? _awayMsg;
  Timer? _tick, _awayTimer, _holdTimer;
  DateTime? _hiddenAt;
  String _track = 'off', _beat = 'off';
  double _vol = 0.5, _hold = 0;
  bool _confirmQuit = false, _saving = false;
  late String _phaseKind;
  late final AnimationController _breathe = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();

  double get _elapsed => math.max(0, DateTime.now().toUtc().difference(_start).inMilliseconds / 1000);
  Phase get _phase => phaseAt(_elapsed, asNum(s['planned_min']).toInt(), (s['work_min'] as num?)?.toInt(), (s['break_min'] as num?)?.toInt());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _phaseKind = _phase.kind;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    WakelockPlus.enable().catchError((_) {});
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    scheduleStudyAlerts(s);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _awayTimer?.cancel();
    _holdTimer?.cancel();
    _breathe.dispose();
    WakelockPlus.disable().catchError((_) {});
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    StudySound.stop();
    super.dispose();
  }

  void _onTick() {
    if (!mounted) return;
    final kind = _phase.kind;
    if (kind != _phaseKind) {
      _phaseKind = kind;
      if (kind == 'break') {
        StudySound.chime();
        HapticFeedback.heavyImpact();
      } else if (kind == 'focus') {
        StudySound.chime(up: true);
        HapticFeedback.mediumImpact();
      } else {
        StudySound.chime();
        HapticFeedback.heavyImpact();
        StudySound.stop();
        setState(() => _track = _beat = 'off');
      }
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (_phaseKind != 'focus' || _hiddenAt != null) return;
      _hiddenAt = DateTime.now();
      Reminders.nudge(const Duration(seconds: 15), 'Your study session is still running', 'Come back and finish what you started.');
    } else if (state == AppLifecycleState.resumed) {
      Reminders.cancelNudge();
      final at = _hiddenAt;
      _hiddenAt = null;
      if (at == null) return;
      final sec = DateTime.now().difference(at).inMilliseconds / 1000;
      if (sec < 3) return;
      setState(() {
        _leaves++;
        _awayMsg = 'You left for ${clockText(sec)}. Back to it.';
      });
      _awayTimer?.cancel();
      _awayTimer = Timer(const Duration(seconds: 8), () => mounted ? setState(() => _awayMsg = null) : null);
      _recordAway(sec);
    }
  }

  Future<void> _recordAway(double sec) async {
    try {
      final row = (await Rows.instance.list('study_sessions', eq: {'id': s['id']}, limit: 1)).firstOrNull;
      if (row == null || row['ended_at'] != null) return;
      await Rows.instance.update('study_sessions', {'id': s['id']}, {
        'leaves': math.min(999, asNum(row['leaves']).toInt() + 1),
        'away_sec': math.min(86400, asNum(row['away_sec']).toInt() + sec.round()),
      });
    } catch (_) {}
  }

  Future<void> _distracted([String? thought]) async {
    final text = (thought ?? '').trim();
    setState(() {
      if (text.isEmpty) {
        _distractions++;
      } else {
        _parked.add(text.length > 200 ? text.substring(0, 200) : text);
      }
    });
    HapticFeedback.selectionClick();
    try {
      final row = (await Rows.instance.list('study_sessions', eq: {'id': s['id']}, limit: 1)).firstOrNull;
      if (row == null || row['ended_at'] != null) return;
      var parked = [row['parked'], if (text.isNotEmpty) text].whereType<String>().where((x) => x.isNotEmpty).join('\n');
      if (parked.length > 2000) parked = parked.substring(parked.length - 2000);
      await Rows.instance.update('study_sessions', {'id': s['id']}, {
        'distractions': math.min(999, asNum(row['distractions']).toInt() + (text.isEmpty ? 1 : 0)),
        'parked': parked.isEmpty ? null : parked,
      });
    } catch (_) {}
  }

  void _startHold() {
    if (_holdTimer != null) return;
    final t0 = DateTime.now();
    _holdTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final p = math.min(1.0, DateTime.now().difference(t0).inMilliseconds / 3000);
      setState(() => _hold = p);
      if (p >= 1) {
        _endHold();
        HapticFeedback.heavyImpact();
        setState(() => _confirmQuit = true);
      }
    });
  }

  void _endHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
    if (mounted) setState(() => _hold = 0);
  }

  Future<void> _finish({required bool early, int? rating, bool? goal, int? stage}) async {
    setState(() => _saving = true);
    try {
      final msg = await finishStudy(s, early: early, rating: rating, goalMet: goal, stage: stage);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text("Couldn't save. Check your connection and try again.")));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ph = _phase;
    final breakTime = ph.kind == 'break';
    return PopScope(
      canPop: false,
      child: Theme(
        data: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: sansFont, colorScheme: const ColorScheme.dark(primary: Color(0xFFA78BFA))),
        child: Scaffold(
          backgroundColor: const Color(0xFF07060F),
          body: Stack(children: [
            Positioned.fill(child: _Glow(breakTime: breakTime)),
            SafeArea(
              child: ph.kind == 'done'
                  ? _Finish(info: widget.info, intent: s['intent'] as String?, parked: _parked, saving: _saving, onFinish: (r, g, st) => _finish(early: false, rating: r, goal: g, stage: st))
                  : _confirmQuit
                      ? _quit(ph)
                      : _running(ph),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _quit(Phase ph) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Icon(Icons.psychology_outlined, size: 44, color: Color(0xFFC4B5FD)),
          const SizedBox(height: 14),
          const Text('End this session early?', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 10),
          Text(
            "You have ${clockText(ph.totalLeft)} to go. Ending now marks it as ended early and it won't count towards your study streak. The focus time so far is still saved.",
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 22),
          _GradientButton(label: 'Keep studying', onTap: () => setState(() => _confirmQuit = false)),
          TextButton(onPressed: _saving ? null : () => _finish(early: true), child: const Text('End now', style: TextStyle(color: Colors.white60))),
        ]),
      );

  Widget _running(Phase ph) {
    final info = widget.info;
    final elapsed = _elapsed;
    final workMin = (s['work_min'] as num?)?.toInt() ?? asNum(s['planned_min']).toInt();
    final phaseTotal = ph.kind == 'focus' ? workMin * 60.0 : asNum(s['break_min']) * 60.0;
    final ring = phaseTotal <= 0 ? 0.0 : math.min(ph.left, phaseTotal) / phaseTotal;
    final breakTime = ph.kind == 'break';
    final breath = elapsed % 14 < 4 ? 'Breathe in' : elapsed % 14 < 8 ? 'Hold' : 'Breathe out';
    Widget chip(String label, bool on, VoidCallback tap) => GestureDetector(
          onTap: tap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: on ? Colors.white : Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
            child: Text(label, style: TextStyle(color: on ? Colors.black : Colors.white70, fontSize: 12, fontWeight: on ? FontWeight.w600 : FontWeight.normal)),
          ),
        );
    final beatHint = studyBeats.firstWhere((b) => b.id == _beat).hint;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.lock, size: 13, color: Colors.white), SizedBox(width: 5), Text('App locked', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600))]),
        ),
        const Spacer(),
        if (info.examName != null)
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
              child: Text(
                '${info.examName}${info.daysLeft != null && info.daysLeft! >= 0 ? ' · ${info.daysLeft == 0 ? 'today' : '${info.daysLeft}d left'}' : ''}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ),
      ]),
      if (_awayMsg != null)
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: const Color(0x26FBBF24), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x4DFCD34D))),
          child: Text(_awayMsg!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFEF3C7), fontSize: 13)),
        ),
      const SizedBox(height: 20),
      Center(
        child: SizedBox(
          width: 280,
          height: 280,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: ring),
            duration: const Duration(seconds: 1),
            builder: (_, v, child) => CustomPaint(painter: _RingPainter(v, breakTime), child: child),
            child: Center(
              child: breakTime
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      AnimatedBuilder(
                        animation: _breathe,
                        builder: (_, _) {
                          final t = _breathe.value * 14;
                          final scale = t < 4 ? 0.7 + 0.3 * (t / 4) : t < 8 ? 1.0 : 1.0 - 0.3 * ((t - 8) / 6);
                          return Transform.scale(
                            scale: scale,
                            child: Container(
                              width: 90,
                              height: 90,
                              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0x8034D399), Color(0x6622D3EE)])),
                              child: const Icon(Icons.coffee_outlined, color: Colors.white),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      Text(breath, style: const TextStyle(color: Color(0xFFA7F3D0), fontWeight: FontWeight.w600)),
                      Text(clockText(ph.left), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                      Text('Break · round ${ph.round} of ${ph.rounds}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                    ])
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('FOCUS', style: TextStyle(color: Color(0xCCDDD6FE), fontSize: 12, letterSpacing: 3, fontWeight: FontWeight.w600)),
                      Text(clockText(ph.left), style: const TextStyle(color: Colors.white, fontSize: 58, fontWeight: FontWeight.w700, letterSpacing: -1, fontFeatures: [FontFeature.tabularFigures()])),
                      if (ph.rounds > 1) Text('Round ${ph.round} of ${ph.rounds}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                    ]),
            ),
          ),
        ),
      ),
      if (ph.rounds > 1) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${clockText(ph.totalLeft)} left in the session', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12))),
      const SizedBox(height: 18),
      Text(info.title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
      if (s['intent'] != null && info.title != s['intent']) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Goal: ${s['intent']}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13))),
      const SizedBox(height: 8),
      Text(breakTime ? 'Stand up, drink water, look at something far away.' : _lines[(elapsed ~/ 120) % _lines.length],
          textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 13, fontStyle: FontStyle.italic)),
      const SizedBox(height: 20),
      Row(children: [
        Expanded(
          child: _DarkTile(
            onTap: () => _distracted(),
            child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.bolt, size: 18, color: Color(0xFFFCD34D)), SizedBox(width: 6), Text('I got distracted', style: TextStyle(color: Colors.white, fontSize: 13))]),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _DarkTile(
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              Text.rich(TextSpan(style: const TextStyle(color: Colors.white70, fontSize: 12), children: [const TextSpan(text: 'Left app '), TextSpan(text: '$_leaves', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))])),
              Text.rich(TextSpan(style: const TextStyle(color: Colors.white70, fontSize: 12), children: [const TextSpan(text: 'Distracted '), TextSpan(text: '$_distractions', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))])),
            ]),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _thought,
            maxLength: 200,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            onSubmitted: (_) => _park(),
            decoration: InputDecoration(
              counterText: '',
              isDense: true,
              hintText: 'A thought popped up? Park it here',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.05),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(style: TextButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.1), foregroundColor: Colors.white), onPressed: _park, child: const Text('Park')),
      ]),
      if (_parked.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${_parked.length} parked for after the session', style: const TextStyle(color: Colors.white54, fontSize: 12))),
      const SizedBox(height: 20),
      const Row(children: [Icon(Icons.music_note, size: 14, color: Colors.white60), SizedBox(width: 6), Text('Calm music', style: TextStyle(color: Colors.white60, fontSize: 12))]),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final t in studyTracks)
          chip(t.label, _track == t.id, () {
            setState(() => _track = t.id);
            StudySound.playMusic(t.id);
          }),
      ]),
      const SizedBox(height: 16),
      const Row(children: [Icon(Icons.headphones, size: 14, color: Colors.white60), SizedBox(width: 6), Text('Binaural beats', style: TextStyle(color: Colors.white60, fontSize: 12))]),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final b in studyBeats)
          chip(b.label, _beat == b.id, () {
            setState(() => _beat = b.id);
            StudySound.playBeats(b.id);
          }),
      ]),
      if (_beat != 'off') Padding(padding: const EdgeInsets.only(top: 6), child: Text('$beatHint. Use headphones: each ear hears a slightly different tone.', style: const TextStyle(color: Colors.white54, fontSize: 12))),
      if (_track != 'off' || _beat != 'off')
        Slider(
          value: _vol,
          onChanged: (v) {
            setState(() => _vol = v);
            StudySound.setVolume(v);
          },
        ),
      const SizedBox(height: 28),
      GestureDetector(
        onTapDown: (_) => _startHold(),
        onTapUp: (_) => _endHold(),
        onTapCancel: _endHold,
        child: Container(
          height: 46,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: 0.1))),
          child: Stack(children: [
            FractionallySizedBox(widthFactor: _hold, child: Container(color: const Color(0x66F43F5E))),
            Center(child: Text(_hold > 0 ? 'Keep holding to give up…' : 'Hold 3 seconds to give up', style: const TextStyle(color: Colors.white54, fontSize: 13))),
          ]),
        ),
      ),
    ]);
  }

  void _park() {
    final t = _thought.text.trim();
    if (t.isEmpty) return;
    _thought.clear();
    _distracted(t);
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.breakTime});
  final bool breakTime;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(seconds: 2),
        child: Stack(key: ValueKey(breakTime), children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(center: const Alignment(0, -0.45), radius: 0.9, colors: [breakTime ? const Color(0x4010B981) : const Color(0x4D6366F1), Colors.transparent]),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(center: const Alignment(0.7, 0.85), radius: 0.7, colors: [breakTime ? const Color(0x2E22D3EE) : const Color(0x2EEC4899), Colors.transparent]),
              ),
            ),
          ),
          if (!breakTime)
            const Positioned.fill(
              child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: Alignment(-0.8, 0.6), radius: 0.6, colors: [Color(0x2E8B5CF6), Colors.transparent]))),
            ),
        ]),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.breakTime);
  final double value;
  final bool breakTime;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 12;
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..color = Colors.white.withValues(alpha: 0.08));
    final rect = Rect.fromCircle(center: c, radius: r);
    final colors = breakTime ? const [Color(0xFF34D399), Color(0xFF22D3EE), Color(0xFF34D399)] : const [Color(0xFFA78BFA), Color(0xFF6366F1), Color(0xFFEC4899), Color(0xFFA78BFA)];
    final sweep = 2 * math.pi * value.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(colors: colors, transform: const GradientRotation(-math.pi / 2)).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.round
      ..color = (breakTime ? const Color(0xFF34D399) : const Color(0xFF8B5CF6)).withValues(alpha: 0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawArc(rect, -math.pi / 2, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.value != value || o.breakTime != breakTime;
}

class _DarkTile extends StatelessWidget {
  const _DarkTile({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withValues(alpha: 0.05),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
        child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: SizedBox(height: 48, child: child)),
      );
}

class _GradientButton extends StatelessWidget {
  const _GradientButton({required this.label, required this.onTap, this.busy = false});
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: busy ? 0.6 : 1,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            height: 50,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(colors: [Color(0xFF8B5CF6), Color(0xFF6366F1), Color(0xFFEC4899)]),
              boxShadow: const [BoxShadow(color: Color(0x4D6366F1), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: busy ? null : onTap,
              child: Center(child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15))),
            ),
          ),
        ),
      );
}

class _Finish extends StatefulWidget {
  const _Finish({required this.info, required this.intent, required this.parked, required this.saving, required this.onFinish});
  final StudyInfo info;
  final String? intent;
  final List<String> parked;
  final bool saving;
  final void Function(int? rating, bool? goal, int? stage) onFinish;
  @override
  State<_Finish> createState() => _FinishState();
}

class _FinishState extends State<_Finish> {
  int? _rating, _stage;
  bool? _goal;

  @override
  Widget build(BuildContext context) {
    Widget pill(String label, bool on, VoidCallback tap) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: GestureDetector(
              onTap: tap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: on ? Colors.white : Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                child: Text(label, style: TextStyle(color: on ? Colors.black : Colors.white70, fontWeight: on ? FontWeight.w700 : FontWeight.normal, fontSize: 13)),
              ),
            ),
          ),
        );
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 20, bottom: 8), child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 14)));
    final ch = widget.info.chapter;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 40, 20, 24), children: [
      Center(
        child: Container(
          width: 66,
          height: 66,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)]),
            boxShadow: [BoxShadow(color: Color(0x4DEC4899), blurRadius: 20, offset: Offset(0, 6))],
          ),
          child: const Icon(Icons.check, color: Colors.white, size: 34),
        ),
      ),
      const SizedBox(height: 14),
      const Text('Session complete', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
      Text(widget.info.title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
      label('How focused were you?'),
      Row(children: [for (var n = 1; n <= 5; n++) pill('$n', _rating == n, () => setState(() => _rating = n))]),
      if (widget.intent != null) ...[
        label('Did you get it done? “${widget.intent}”'),
        Row(children: [pill('Yes', _goal == true, () => setState(() => _goal = true)), pill('Not yet', _goal == false, () => setState(() => _goal = false))]),
      ],
      if (ch != null) ...[
        label('How far are you with ${ch.name}?'),
        Row(children: [
          for (var st = 1; st <= 3; st++) pill(st == 3 && ch.stage == 3 ? 'Revised again' : studyStageLabels[st], _stage == st, () => setState(() => _stage = _stage == st ? null : st)),
        ]),
      ],
      if (widget.parked.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 20),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: 0.1))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Thoughts you parked', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            for (final p in widget.parked) Text('• $p', style: const TextStyle(color: Colors.white, fontSize: 14)),
          ]),
        ),
      const SizedBox(height: 24),
      _GradientButton(label: widget.saving ? 'Saving…' : 'Finish and unlock the app', busy: widget.saving, onTap: () => widget.onFinish(_rating, _goal, _stage)),
    ]);
  }
}
