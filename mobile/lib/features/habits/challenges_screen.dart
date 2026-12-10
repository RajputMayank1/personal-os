import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import '../pro/pro_gate.dart';
import 'challenges.dart';
import 'habit_colors.dart';
import 'habit_tile.dart';
import 'habits_store.dart';

const maxHabits = 30;

/// done | partial | missed | rest | today | future
typedef ChallengeDay = ({String date, int day, String state});

class ChallengeProgress {
  ChallengeProgress(this.day, this.days, this.fullDays, this.phase, this.finished, this.rate);

  /// Today's day of the challenge, 1..days; days + 1 once it's over.
  final int day;
  final List<ChallengeDay> days;
  final int fullDays, phase;
  final bool finished;
  final int? rate;
}

int challengeDay(String start, String date) => parseIso(date).difference(parseIso(start)).inDays + 1;

/// How far along a challenge is, from the habits it added and their logs.
ChallengeProgress challengeProgress(HabitChallenge c, String start, List<Habit> habits, Map<String, Map<String, HabitLog>> logs, String today) {
  final end = addDays(start, c.days - 1);
  final dayNo = math.min(c.days + 1, math.max(1, challengeDay(start, today)));
  var fullDays = 0, due = 0, done = 0;
  final days = <ChallengeDay>[];
  for (var i = 0; i < c.days; i++) {
    final date = addDays(start, i), day = i + 1;
    if (date.compareTo(today) > 0) {
      days.add((date: date, day: day, state: 'future'));
      continue;
    }
    var dueN = 0, ok = 0;
    for (final h in habits) {
      if (!h.isDue(date, weekdayBit(date))) continue;
      final s = logs[h.id]?[date]?.status;
      if (s == 'pause') continue;
      if (date == today && s != 'done' && s != 'freeze') {
        dueN++;
        continue;
      }
      dueN++;
      due++;
      if (s == 'done' || s == 'freeze') {
        ok++;
        if (s == 'done') done++;
      }
    }
    if (date == today) {
      if (dueN > 0 && ok == dueN) {
        fullDays++;
        days.add((date: date, day: day, state: 'done'));
      } else {
        days.add((date: date, day: day, state: 'today'));
      }
    } else if (dueN == 0) {
      days.add((date: date, day: day, state: 'rest'));
    } else if (ok == dueN) {
      fullDays++;
      days.add((date: date, day: day, state: 'done'));
    } else {
      days.add((date: date, day: day, state: ok > 0 ? 'partial' : 'missed'));
    }
  }
  final idx = c.phases.indexWhere((p) => dayNo >= p.from && dayNo <= p.to);
  return ChallengeProgress(dayNo, days, fullDays, idx == -1 ? c.phases.length - 1 : idx, today.compareTo(end) > 0, due > 0 ? (done / due * 100).round() : null);
}

HabitChallenge? findChallenge(String slug) => challenges.where((c) => c.slug == slug).firstOrNull;

/// Starts a guided challenge: adds its habits, each from the day its phase begins.
Future<String> startChallenge(HabitChallenge c, String today) async {
  final active = await Rows.instance.list('habits', eq: {'archived': false});
  final have = {for (final h in active) '${h['name']}'.toLowerCase()};
  final toAdd = c.habits.where((h) => !have.contains(h.name.toLowerCase())).toList();
  if (active.length + toAdd.length > maxHabits) throw ApiError('This adds ${toAdd.length} habits and you can have up to $maxHabits. Archive a few first.');
  final run = await Rows.instance.insert('habit_challenges', {'slug': c.slug, 'start_date': today});
  try {
    for (final (i, h) in toAdd.indexed) {
      await Rows.instance.insert('habits', {
        'name': h.name,
        'emoji': h.emoji,
        'kind': h.kind,
        'days': h.days ?? 127,
        'color': c.color,
        'time_of_day': h.time,
        'goal_value': h.goalValue,
        'goal_unit': h.goalUnit,
        'money_per_day': h.moneyPerDay,
        'start_date': addDays(today, h.startDay - 1),
        'sort_order': active.length + i,
        'challenge_id': run['id'],
      });
    }
  } catch (e) {
    await Rows.instance.delete('habits', {'challenge_id': run['id']});
    await Rows.instance.delete('habit_challenges', {'id': run['id']});
    rethrow;
  }
  return "Day 1 of ${c.title}. You've got this.";
}

/// Ends a challenge run (finished or left early). Its habits stay unless you archive them.
Future<String> endChallenge(String id, {required bool finished, required bool archive, required String today}) async {
  await Rows.instance.update('habit_challenges', {'id': id, 'status': 'active'}, {'status': finished ? 'done' : 'left', 'ended_on': today});
  final habits = await Rows.instance.list('habits', eq: {'challenge_id': id});
  for (final h in habits) {
    // Habits that haven't started yet have no history worth keeping.
    if ('${h['start_date']}'.compareTo(today) > 0) {
      await Rows.instance.delete('habits', {'id': h['id']});
    } else if (archive) {
      await Rows.instance.update('habits', {'id': h['id']}, {'archived': true});
    }
  }
  return finished ? 'Challenge complete 🏆' : archive ? 'Challenge stopped. Its habits are archived with their history.' : 'Challenge stopped. You kept its habits.';
}

bool _locked(HabitChallenge c) => c.pro && !Pro.pro;

/// Guided plans that add a few habits at a time, in phases, so they stick.
class ChallengesScreen extends StatefulWidget {
  const ChallengesScreen({super.key, required this.store});
  final HabitsStore store;
  @override
  State<ChallengesScreen> createState() => _ChallengesScreenState();
}

class _ChallengesScreenState extends State<ChallengesScreen> with Loader {
  List<Map<String, dynamic>> _runs = [];

  @override
  Future<void> fetch() async => _runs = await Rows.instance.list('habit_challenges', order: 'start_date', ascending: false);

  Future<void> _open(HabitChallenge c) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ChallengeScreen(slug: c.slug, store: widget.store)));
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final active = _runs.where((r) => r['status'] == 'active').toList();
    final done = _runs.where((r) => r['status'] == 'done').map((r) => findChallenge('${r['slug']}')?.title).whereType<String>().toList();
    return AreaPage(
      title: 'Challenges',
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await widget.store.load();
                await reload();
              },
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                Text('Guided plans that add a few habits at a time, in phases, so they stick. Every habit is yours to keep at the end.', style: TextStyle(color: p.muted, fontSize: 13)),
                if (active.isNotEmpty) ...[
                  _heading(context, 'In progress'),
                  for (final r in active)
                    if (findChallenge('${r['slug']}') case final c?)
                      _ChallengeCard(
                        c: c,
                        progress: challengeProgress(c, '${r['start_date']}', widget.store.habits.where((h) => h.challengeId == r['id']).toList(), widget.store.logs, today),
                        onTap: () => _open(c),
                      ),
                ],
                _heading(context, active.isNotEmpty ? 'More challenges' : 'Pick one to start'),
                for (final c in challenges.where((c) => !active.any((r) => r['slug'] == c.slug))) _ChallengeCard(c: c, locked: _locked(c), onTap: () => _open(c)),
                if (done.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('🏆 Completed: ${done.join(', ')}', style: TextStyle(color: p.muted, fontSize: 13))),
              ]),
            ),
    );
  }

  Widget _heading(BuildContext context, String t) =>
      Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: Text(t, style: TextStyle(color: context.pal.text, fontWeight: FontWeight.w700, fontSize: 15)));
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({required this.c, this.progress, this.locked = false, required this.onTap});
  final HabitChallenge c;
  final ChallengeProgress? progress;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final col = habitColor(c.color, p.accent);
    final pr = progress;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [col.withValues(alpha: 0.18), col.withValues(alpha: 0.06)]),
              border: Border.all(color: col.withValues(alpha: 0.3)),
            ),
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              Positioned(right: -8, bottom: -14, child: Text(c.emoji, style: const TextStyle(fontSize: 76))),
              Padding(
                padding: const EdgeInsets.all(16),
                child: FractionallySizedBox(
                  widthFactor: 0.75,
                  alignment: Alignment.centerLeft,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      pr != null && !pr.finished ? 'DAY ${math.min(pr.day, c.days)}/${c.days}' : pr?.finished ?? false ? 'FINISHED, SEE HOW YOU DID' : '${c.days} DAYS${locked ? ' · PRO' : ''}',
                      style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 2),
                    Text(c.title, style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(c.tagline, style: TextStyle(color: p.muted, fontSize: 13)),
                    if (pr != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: math.min(pr.day, c.days) / c.days, minHeight: 6, backgroundColor: p.surface.withValues(alpha: 0.7), color: col),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(20)),
                      child: Text(pr != null ? 'Continue ›' : 'See the plan ›', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One challenge: what it gives you, your days, today's habits and the plan.
class ChallengeScreen extends StatefulWidget {
  const ChallengeScreen({super.key, required this.slug, required this.store});
  final String slug;
  final HabitsStore store;
  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> with Loader {
  List<Map<String, dynamic>> _runs = [];
  bool _ask = false, _busy = false;
  late final HabitChallenge c = findChallenge(widget.slug)!;

  @override
  Future<void> fetch() async => _runs = await Rows.instance.list('habit_challenges', eq: {'slug': widget.slug});

  Map<String, dynamic>? get _run => _runs.where((r) => r['status'] == 'active').firstOrNull;

  Future<void> _start() async {
    if (_locked(c)) return openPro(context);
    setState(() => _busy = true);
    String? msg;
    final ok = await attempt(context, () async => msg = await startChallenge(c, todayIso()));
    if (ok) {
      HapticFeedback.mediumImpact();
      await widget.store.load();
      if (mounted) toast(context, msg!);
      await reload();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _end(bool finished, bool archive) async {
    setState(() => _busy = true);
    String? msg;
    final ok = await attempt(context, () async => msg = await endChallenge('${_run!['id']}', finished: finished, archive: archive, today: todayIso()));
    if (ok) {
      HapticFeedback.heavyImpact();
      await widget.store.load();
      if (mounted) toast(context, msg!);
      await reload();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final col = habitColor(c.color, p.accent);
    final run = _run;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final mine = run == null ? <Habit>[] : widget.store.habits.where((h) => h.challengeId == run['id']).toList();
        final pr = run == null ? null : challengeProgress(c, '${run['start_date']}', mine, widget.store.logs, today);
        final finishedBefore = _runs.where((r) => r['status'] == 'done').length;
        return AreaPage(
          title: c.title,
          body: loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                  Container(
                    clipBehavior: Clip.hardEdge,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [col.withValues(alpha: 0.22), col.withValues(alpha: 0.06)]),
                    ),
                    child: Stack(children: [
                      Positioned(right: -6, top: -6, child: Text(c.emoji, style: const TextStyle(fontSize: 88))),
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(pr != null ? (pr.finished ? 'FINISHED' : 'DAY ${pr.day} OF ${c.days}') : '${c.days}-DAY CHALLENGE',
                              style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                          SizedBox(width: 220, child: Text(c.title, style: TextStyle(color: p.text, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5))),
                          SizedBox(width: 220, child: Text(c.tagline, style: TextStyle(color: p.muted, fontSize: 13))),
                          const SizedBox(height: 14),
                          Row(children: [
                            for (final (emoji, label) in c.outcomes.take(3))
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                  decoration: BoxDecoration(color: p.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(12)),
                                  child: Column(children: [
                                    Text(emoji, style: const TextStyle(fontSize: 20)),
                                    Text(label, textAlign: TextAlign.center, style: TextStyle(color: p.text, fontSize: 11)),
                                  ]),
                                ),
                              ),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                  if (pr != null) ...[
                    const SizedBox(height: 12),
                    GlassCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        CardTitle('Your ${c.days} days',
                            trailing: Text('${pr.fullDays} full day${pr.fullDays == 1 ? '' : 's'}${pr.rate != null ? ' · ${pr.rate}% of habits done' : ''}', style: TextStyle(color: p.muted, fontSize: 12))),
                        GridView.count(
                          crossAxisCount: 7,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                          children: [for (final d in pr.days) _Dot(d: d, color: col)],
                        ),
                      ]),
                    ),
                  ],
                  if (pr != null && !pr.finished && mine.any((h) => h.isDue(today, weekdayBit(today)))) ...[
                    const SizedBox(height: 12),
                    GlassCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const CardTitle('Today'),
                        for (final h in mine.where((h) => h.isDue(today, weekdayBit(today)))) HabitTile(habit: h, store: widget.store, date: today),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text('The plan', style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 10),
                  for (final (i, ph) in c.phases.indexed) _phase(context, i, ph, pr, run, col),
                  Row(children: [
                    Container(width: 22, height: 22, decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle), child: const Icon(Icons.emoji_events, size: 14, color: Colors.white)),
                    const SizedBox(width: 10),
                    const Text('CHALLENGE COMPLETE!', style: TextStyle(color: Color(0xFFD97706), fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                  ]),
                  const SizedBox(height: 20),
                  if (run != null)
                    (_ask || (pr?.finished ?? false))
                        ? GlassCard(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text((pr?.finished ?? false) ? 'You made it to the end! Keep these habits going?' : "Stop the challenge? Habits that haven't started yet are removed.", style: TextStyle(color: p.text)),
                              const SizedBox(height: 10),
                              Wrap(spacing: 8, children: [
                                FilledButton(onPressed: _busy ? null : () => _end(pr?.finished ?? false, false), child: const Text('Keep the habits')),
                                OutlinedButton(onPressed: _busy ? null : () => _end(pr?.finished ?? false, true), child: const Text('Archive them')),
                                if (!(pr?.finished ?? false)) TextButton(onPressed: () => setState(() => _ask = false), child: const Text('Cancel')),
                              ]),
                            ]),
                          )
                        : Center(child: TextButton(onPressed: () => setState(() => _ask = true), child: Text('Stop this challenge', style: TextStyle(color: p.muted))))
                  else ...[
                    if (_locked(c))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [Icon(Icons.lock_outline, size: 16, color: p.muted), const SizedBox(width: 6), Expanded(child: Text(proPitch['challenges']!, style: TextStyle(color: p.muted, fontSize: 13)))]),
                      ),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: col),
                      onPressed: _busy ? null : _start,
                      child: Text(_locked(c) ? 'See Pro' : _busy ? 'Starting…' : 'Start the ${c.days}-day challenge'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Adds ${c.habits.length} habits, a few at a time. Already tracking one of them? It's left as it is.${finishedBefore > 0 ? " You've finished this ${finishedBefore == 1 ? 'once' : '$finishedBefore times'} before." : ''}",
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ],
                ]),
        );
      },
    );
  }

  Widget _phase(BuildContext context, int i, ChallengePhase ph, ChallengeProgress? pr, Map<String, dynamic>? run, Color col) {
    final p = context.pal;
    const tones = [Color(0xFF0EA5E9), Color(0xFFF43F5E), Color(0xFF10B981), Color(0xFF8B5CF6)];
    final now = pr != null && !pr.finished && pr.phase == i;
    final past = pr != null && (pr.finished || pr.phase > i);
    final adds = c.habits.where((h) => h.startDay == ph.from).toList();
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 22,
          child: Column(children: [
            const SizedBox(height: 16),
            Container(width: 12, height: 12, decoration: BoxDecoration(color: tones[i % tones.length], shape: BoxShape.circle, border: Border.all(color: p.bg, width: 3))),
            Expanded(child: Container(width: 2, color: p.border)),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Opacity(
            opacity: past ? 0.7 : 1,
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: now ? col.withValues(alpha: 0.12) : p.surface.withValues(alpha: 0.6),
                border: Border.all(color: now ? col.withValues(alpha: 0.4) : p.border),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('DAY ${ph.from}–${ph.to}${now ? " · YOU'RE HERE" : ''}${past ? ' · DONE' : ''}', style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                Text(ph.title, style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(ph.tip, style: TextStyle(color: p.muted, fontSize: 13)),
                if (adds.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final a in adds)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(20)),
                        child: Text('${a.emoji} ${a.name}${a.goalValue != null ? ' · ${a.goalValue} ${a.goalUnit ?? ''}' : ''}', style: TextStyle(color: p.text, fontSize: 12)),
                      ),
                  ]),
                ],
                if (run != null && ph.from > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(past || now ? 'Added to your habits' : 'Joins your habits on ${shortDate(addDays('${run['start_date']}', ph.from - 1))}', style: TextStyle(color: p.muted, fontSize: 11)),
                  ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.d, required this.color});
  final ChallengeDay d;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (bg, fg, border) = switch (d.state) {
      'done' => (color, Colors.white, null),
      'partial' => (color.withValues(alpha: 0.18), color, null),
      'today' => (Colors.transparent, p.text, Border.all(color: p.accent, width: 2)),
      'future' => (Colors.transparent, p.muted.withValues(alpha: 0.6), Border.all(color: p.border)),
      _ => (p.surface2, p.muted, null),
    };
    return Tooltip(
      message: 'Day ${d.day}, ${shortDate(d.date)}: ${d.state}',
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: border),
        child: Text('${d.day}', style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600, decoration: d.state == 'missed' ? TextDecoration.lineThrough : null)),
      ),
    );
  }
}
