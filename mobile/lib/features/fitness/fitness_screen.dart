import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'exercise_figure.dart';
import 'library.dart';
import 'plan.dart';

/// Your active fitness goal and the dates you've worked out for it.
Future<({FitnessGoal goal, Set<String> done})?> loadFitness() async {
  final goals = await Rows.instance.list('fitness_goals', eq: {'active': true}, limit: 1);
  if (goals.isEmpty) return null;
  final g = FitnessGoal.fromRow(goals.first);
  final logs = await Rows.instance.list('workout_logs', eq: {'goal_id': g.id});
  return (goal: g, done: {for (final l in logs) '${l['done_on']}'});
}

Future<void> setWorkoutDone(String goalId, String date, bool done) async {
  if (done) {
    await Rows.instance.addMissing('workout_logs', [
      {'goal_id': goalId, 'done_on': date}
    ], onConflict: 'goal_id,done_on');
  } else {
    await Rows.instance.delete('workout_logs', {'goal_id': goalId, 'done_on': date});
  }
}

/// A workout plan for your goal, at home with no equipment or at the gym,
/// with an animated guide for every exercise and a library of both.
class FitnessScreen extends StatefulWidget {
  const FitnessScreen({super.key});
  @override
  State<FitnessScreen> createState() => _FitnessScreenState();
}

class _FitnessScreenState extends State<FitnessScreen> with Loader {
  ({FitnessGoal goal, Set<String> done})? _f;
  bool _editing = false;
  final _today = todayIso();

  @override
  Future<void> fetch() async => _f = await loadFitness();

  Future<void> _mark(bool on) async {
    final f = _f!;
    if (await attempt(context, () => setWorkoutDone(f.goal.id, _today, on), done: on ? 'Workout done. Nice work!' : null)) {
      if (on) HapticFeedback.mediumImpact();
      setState(() => on ? f.done.add(_today) : f.done.remove(_today));
    }
  }

  /// Switch the plan between home and gym. Done workouts are kept.
  Future<void> _setPlace(String place) async {
    final g = _f?.goal;
    if (g == null || g.place == place) return;
    HapticFeedback.selectionClick();
    final label = workoutPlaces.firstWhere((x) => x.id == place).label;
    if (await attempt(context, () => Rows.instance.update('fitness_goals', {'id': g.id}, {'place': place}), done: 'Switched to $label')) reload();
  }

  Future<void> _end() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('End this goal?'),
        content: const Text('Your workout history is kept.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('End goal'))],
      ),
    );
    if (yes != true || !mounted) return;
    if (await attempt(context, () => Rows.instance.update('fitness_goals', {'id': _f!.goal.id}, {'active': false}), done: 'Goal ended')) reload();
  }

  @override
  Widget build(BuildContext context) {
    return AreaPage(
      title: 'Fitness',
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                if (_f == null || _editing)
                  GlassCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CardTitle(_f == null ? 'Set a fitness goal' : 'Change your goal'),
                      if (_f == null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            "Tell us what you want to achieve, by when, and whether you train at home or at the gym. You'll get a plan with an animated guide for every exercise.",
                            style: TextStyle(color: context.pal.muted, fontSize: 13),
                          ),
                        ),
                      GoalForm(
                        today: _today,
                        current: _editing ? _f?.goal : null,
                        onCancel: _editing ? () => setState(() => _editing = false) : null,
                        onSaved: () {
                          _editing = false;
                          reload();
                        },
                      ),
                    ]),
                  )
                else
                  ..._plan(context, _f!),
                if (_f == null || _editing) ...[const SizedBox(height: 12), LibraryLink(place: _f?.goal.place ?? 'home', level: _f?.goal.level ?? 'beginner')],
              ]),
            ),
    );
  }

  List<Widget> _plan(BuildContext context, ({FitnessGoal goal, Set<String> done}) f) {
    final p = context.pal;
    final g = f.goal;
    final plan = buildPlan(g);
    final todays = plan.where((s) => s.date == _today).firstOrNull;
    final next = plan.where((s) => s.date.compareTo(_today) > 0).firstOrNull;
    final ended = _today.compareTo(g.endDate) > 0;
    final doneCount = plan.where((s) => f.done.contains(s.date)).length;
    final pct = plan.isEmpty ? 0.0 : doneCount / plan.length;
    final daysLeft = parseIso(g.endDate).difference(parseIso(_today)).inDays + 1;
    final isDone = todays != null && f.done.contains(todays.date);
    return [
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fitnessCategories.firstWhere((c) => c.id == g.category, orElse: () => fitnessCategories.first).emoji, style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('“${g.goalText}”', style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 2),
                Text('${categoryLabel(g.category)} · ${g.daysPerWeek} days a week · ${g.minutes} min · by ${shortDate(g.endDate)}', style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
            ),
            PopupMenuButton<String>(
              onSelected: (v) => v == 'edit' ? setState(() => _editing = true) : _end(),
              itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Change goal')), PopupMenuItem(value: 'end', child: Text('End goal'))],
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: p.border, color: pct >= 1 ? p.good : p.accent),
              ),
            ),
            const SizedBox(width: 10),
            Text('$doneCount of ${plan.length} workouts', style: TextStyle(color: p.text, fontSize: 13, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 4),
          Text(ended ? 'Your plan has ended.' : daysLeft == 1 ? 'Last day of your plan.' : '$daysLeft days to go.', style: TextStyle(color: p.muted, fontSize: 12)),
          if (plan.length <= 70) ...[const SizedBox(height: 10), _Schedule(plan: plan, done: f.done, today: _today)],
        ]),
      ),
      const SizedBox(height: 12),
      PlacePicker(value: g.place, onChanged: _setPlace),
      const SizedBox(height: 10),
      LibraryLink(place: g.place, level: g.level),
      const SizedBox(height: 8),
      const SizedBox(height: 12),
      if (ended)
        EmptyState(
          emoji: doneCount >= plan.length * 0.75 ? '🎉' : '🏁',
          title: '${doneCount >= plan.length * 0.75 ? 'Great job, you did' : 'You did'} $doneCount of ${plan.length} workouts.',
          hint: 'Set a new goal to keep going. Try a step up in level or a longer plan.',
          action: FilledButton(onPressed: () => setState(() => _editing = true), child: const Text('Set a new goal')),
        )
      else if (todays != null) ...[
        Row(children: [
          Expanded(child: Text("Today's workout", style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 17))),
          if (isDone) ...[
            Icon(Icons.check_circle, color: p.good, size: 18),
            const SizedBox(width: 4),
            Text('Done', style: TextStyle(color: p.good, fontWeight: FontWeight.w600)),
            TextButton(onPressed: () => _mark(false), child: const Text('Undo')),
          ],
        ]),
        const SizedBox(height: 8),
        if (!isDone)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () async {
                final finished = await Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => WorkoutPlayer(session: todays)));
                if (finished == true) _mark(true);
              },
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start guided workout'),
            ),
          ),
        SessionView(session: todays),
        if (!isDone) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => _mark(true), icon: const Icon(Icons.check), label: const Text('Mark workout done')),
        ],
      ] else ...[
        GlassCard(
          child: Text.rich(TextSpan(style: TextStyle(color: p.text, fontSize: 13), children: [
            const TextSpan(text: 'Rest day. ', style: TextStyle(fontWeight: FontWeight.w700)),
            const TextSpan(text: 'Muscles get stronger while they recover. A walk or some stretching is a good idea.'),
            if (next != null) ...[
              const TextSpan(text: ' Next workout: '),
              TextSpan(text: next.date == addDays(_today, 1) ? 'tomorrow' : shortDate(next.date), style: const TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(text: '.'),
            ],
          ])),
        ),
        if (next != null)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Preview the next workout', style: TextStyle(color: p.accent, fontSize: 14, fontWeight: FontWeight.w600)),
              children: [SessionView(session: next)],
            ),
          ),
      ],
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline, size: 14, color: p.muted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            "Move at a pace that feels comfortable and stop if anything hurts. If you have an injury, a heart condition or are pregnant, check with a doctor first. This isn't medical advice.",
            style: TextStyle(color: p.muted, fontSize: 11),
          ),
        ),
      ]),
    ];
  }
}

/// Dots for every workout in the plan: done, missed, today, upcoming.
class _Schedule extends StatelessWidget {
  const _Schedule({required this.plan, required this.done, required this.today});
  final List<Session> plan;
  final Set<String> done;
  final String today;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Wrap(spacing: 4, runSpacing: 4, children: [
      for (final s in plan)
        () {
          final isDone = done.contains(s.date);
          final state = isDone ? 'done' : s.date == today ? 'today' : s.date.compareTo(today) < 0 ? 'missed' : 'upcoming';
          return Tooltip(
            message: '${shortDate(s.date)}: $state',
            child: Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: switch (state) { 'done' => p.good, 'today' => p.accent, 'missed' => p.border, _ => Colors.transparent },
                border: state == 'upcoming' ? Border.all(color: p.border) : null,
              ),
              child: isDone
                  ? const Icon(Icons.check, size: 13, color: Colors.white)
                  : Text('${int.parse(s.date.substring(8))}', style: TextStyle(fontSize: 10, color: state == 'today' ? p.onAccent : p.muted)),
            ),
          );
        }(),
    ]);
  }
}

class SessionView extends StatelessWidget {
  const SessionView({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Part(title: 'Warm up', icon: Icons.schedule, items: session.warmup),
        _Part(
          title: session.rounds > 1 ? 'Main workout · repeat ${session.rounds} times' : 'Main workout',
          icon: Icons.fitness_center,
          items: session.main,
          note: session.place == 'gym'
              ? 'Rest 60–90 seconds between sets. Pick a weight where the last two reps feel hard but your form stays clean.'
              : session.rounds > 1
                  ? 'Do each exercise once, rest a minute, then go round again.'
                  : 'Rest 30–60 seconds between sets.',
        ),
        _Part(title: 'Cool down', icon: Icons.flag_outlined, items: session.cooldown),
      ]);
}

class _Part extends StatelessWidget {
  const _Part({required this.title, required this.icon, required this.items, this.note});
  final String title;
  final IconData icon;
  final List<Item> items;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 14, color: p.muted),
          const SizedBox(width: 6),
          Text(title.toUpperCase(), style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
        ]),
        if (note != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note!, style: TextStyle(color: p.muted, fontSize: 12))),
        const SizedBox(height: 8),
        for (final it in items) Padding(padding: const EdgeInsets.only(bottom: 8), child: ExerciseCard(item: it)),
      ]),
    );
  }
}

class ExerciseCard extends StatelessWidget {
  const ExerciseCard({super.key, required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final e = item.exercise;
    return GlassCard(
      padding: const EdgeInsets.all(8),
      onTap: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => ExerciseSheet(item: item)),
      child: Row(children: [
        ExerciseFigure(exercise: e),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.name, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
            Text(formatDose(item.dose), style: TextStyle(color: p.accent, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
            Text(e.kit == null ? e.area : '${e.area} · ${e.kit}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
        ),
        Icon(Icons.chevron_right, color: p.muted),
      ]),
    );
  }
}

/// How to do one exercise: a big animation, the steps and a tip.
class ExerciseSheet extends StatelessWidget {
  const ExerciseSheet({super.key, required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final e = item.exercise;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: ExerciseFigure(exercise: e, width: 260, height: 220)),
          const SizedBox(height: 14),
          Text(e.name, style: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w700)),
          Text('${formatDose(item.dose)} · ${e.area}', style: TextStyle(color: p.accent, fontWeight: FontWeight.w600)),
          if (e.kit != null) ...[
            const SizedBox(height: 6),
            Row(children: [
              Icon(Icons.fitness_center, size: 14, color: p.muted),
              const SizedBox(width: 6),
              Expanded(child: Text("You'll need: ${e.kit}", style: TextStyle(color: p.muted, fontSize: 13))),
            ]),
          ],
          const SizedBox(height: 12),
          for (final (i, s) in e.steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
                  child: Text('${i + 1}', style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(s, style: TextStyle(color: p.text, fontSize: 14))),
              ]),
            ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            child: Text.rich(TextSpan(style: TextStyle(color: p.text, fontSize: 13), children: [const TextSpan(text: 'Tip: ', style: TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: e.tip)])),
          ),
        ]),
      ),
    );
  }
}

/// A full-screen, step-by-step workout: one exercise at a time, with a
/// countdown for timed moves.
class WorkoutPlayer extends StatefulWidget {
  const WorkoutPlayer({super.key, required this.session});
  final Session session;
  @override
  State<WorkoutPlayer> createState() => _WorkoutPlayerState();
}

class _WorkoutPlayerState extends State<WorkoutPlayer> {
  late final List<(String, Item)> _steps = [
    for (final it in widget.session.warmup) ('Warm up', it),
    for (var r = 1; r <= widget.session.rounds; r++)
      for (final it in widget.session.main) (widget.session.rounds > 1 ? 'Round $r of ${widget.session.rounds}' : 'Main workout', it),
    for (final it in widget.session.cooldown) ('Cool down', it),
  ];
  int _i = 0;
  int _set = 1;
  int? _left;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Item get _item => _steps[_i].$2;

  void _startTimer() {
    final secs = _item.dose.seconds;
    if (secs == null) return;
    _timer?.cancel();
    setState(() => _left = secs);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left = (_left ?? 1) - 1);
      if ((_left ?? 0) <= 3 && (_left ?? 0) > 0) HapticFeedback.selectionClick();
      if ((_left ?? 0) <= 0) {
        t.cancel();
        HapticFeedback.heavyImpact();
        _next();
      }
    });
  }

  void _next() {
    _timer?.cancel();
    setState(() {
      _left = null;
      if (_set < _item.dose.sets) {
        _set++;
      } else if (_i < _steps.length - 1) {
        _i++;
        _set = 1;
      } else {
        Navigator.of(context).pop(true);
      }
    });
  }

  void _back() {
    _timer?.cancel();
    setState(() {
      _left = null;
      if (_set > 1) {
        _set--;
      } else if (_i > 0) {
        _i--;
        _set = 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (part, it) = _steps[_i];
    final e = it.exercise;
    final d = it.dose;
    final amount = d.reps != null ? '${d.reps} reps' : '${d.seconds} seconds';
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text('${_i + 1} of ${_steps.length}'), leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context, false))),
      body: Aurora(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: (_i + 1) / _steps.length, minHeight: 4, backgroundColor: p.border, color: p.accent),
              ),
              const SizedBox(height: 16),
              Text(part.toUpperCase(), style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1)),
              const SizedBox(height: 6),
              Text(e.name, textAlign: TextAlign.center, style: TextStyle(color: p.text, fontSize: 26, fontWeight: FontWeight.w800)),
              Text('Set $_set of ${d.sets} · $amount${d.perSide ? ' each side' : ''}', style: TextStyle(color: p.accent, fontWeight: FontWeight.w600)),
              Expanded(child: Center(child: ExerciseFigure(key: ValueKey(e.id), exercise: e, width: 300, height: 260))),
              if (_left != null)
                Text('$_left', style: TextStyle(color: p.text, fontSize: 64, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()]))
              else
                Text(e.tip, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 20),
              Row(children: [
                IconButton.outlined(onPressed: _i == 0 && _set == 1 ? null : _back, icon: const Icon(Icons.skip_previous_rounded)),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: d.seconds != null && _left == null ? _startTimer : _next,
                    child: Text(d.seconds != null && _left == null
                        ? 'Start ${d.seconds} s'
                        : _i == _steps.length - 1 && _set == d.sets
                            ? 'Finish workout'
                            : 'Next'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// "What do you want to achieve?" The focus is guessed from what you type.
class GoalForm extends StatefulWidget {
  const GoalForm({super.key, required this.today, this.current, this.onCancel, required this.onSaved});
  final String today;
  final FitnessGoal? current;
  final VoidCallback? onCancel;
  final VoidCallback onSaved;
  @override
  State<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<GoalForm> {
  static const _examples = ['Lose 3 kg', 'Do 20 push-ups', 'Run 5 km without stopping', 'Get rid of back pain', 'Touch my toes', 'Flat stomach'];
  static const _byWhen = [(7, '1 week'), (14, '2 weeks'), (30, '1 month'), (60, '2 months')];
  late final _text = TextEditingController(text: widget.current?.goalText ?? '');
  late String? _category = widget.current?.category;
  late bool _picked = widget.current != null;
  late String _level = widget.current?.level ?? 'beginner';
  late int _days = widget.current?.daysPerWeek ?? 3;
  late int _minutes = widget.current?.minutes ?? 20;
  late String _place = widget.current?.place ?? 'home';
  late int _by = () {
    final c = widget.current;
    if (c == null) return 30;
    final len = parseIso(c.endDate).difference(parseIso(c.startDate)).inDays + 1;
    return _byWhen.map((x) => x.$1).reduce((best, d) => (d - len).abs() < (best - len).abs() ? d : best);
  }();
  bool _saving = false;

  void _type(String t) => setState(() {
        if (_text.text != t) _text.text = t;
        if (!_picked) _category = inferGoal(t);
      });

  Future<void> _save() async {
    final text = _text.text.trim();
    if (text.isEmpty) return toast(context, "Tell us what you'd like to achieve");
    if (_category == null) return toast(context, 'Pick what to focus on');
    setState(() => _saving = true);
    final ok = await attempt(context, () async {
      final active = await Rows.instance.list('fitness_goals', eq: {'active': true});
      for (final g in active) {
        await Rows.instance.update('fitness_goals', {'id': g['id']}, {'active': false});
      }
      await Rows.instance.insert('fitness_goals', {
        'goal_text': text.length > 200 ? text.substring(0, 200) : text,
        'category': _category,
        'level': _level,
        'days_per_week': _days,
        'minutes': _minutes,
        'start_date': widget.today,
        'end_date': addDays(widget.today, _by - 1),
        'active': true,
        'place': _place,
      });
    }, done: 'Your plan is ready');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget label(String s) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(s, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)));
    Widget chips<T>(List<(T, String)> opts, T value, ValueChanged<T> on) => Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (v, l) in opts) ChoiceChip(label: Text(l), selected: value == v, showCheckmark: false, onSelected: (_) => setState(() => on(v))),
        ]);
    final cat = fitnessCategories.where((c) => c.id == _category).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(controller: _text, maxLength: 200, onChanged: _type, decoration: const InputDecoration(labelText: 'What do you want to achieve?', hintText: 'e.g. Lose 3 kg, or do 20 push-ups')),
      if (_text.text.isEmpty)
        Wrap(spacing: 6, runSpacing: 6, children: [for (final ex in _examples) ActionChip(label: Text(ex, style: const TextStyle(fontSize: 12)), onPressed: () => _type(ex))]),
      label('Where do you work out?'),
      PlacePicker(value: _place, compact: true, onChanged: (v) => setState(() => _place = v)),
      label(_category != null && !_picked ? 'Focus (we guessed from what you wrote, tap to change)' : 'Focus'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final c in fitnessCategories)
          ChoiceChip(
            avatar: Text(c.emoji),
            label: Text(c.label),
            selected: _category == c.id,
            showCheckmark: false,
            onSelected: (_) => setState(() {
              _category = c.id;
              _picked = true;
            }),
          ),
      ]),
      if (cat != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${cat.blurb}.', style: TextStyle(color: p.muted, fontSize: 12))),
      label('Your fitness level'),
      chips([for (final l in fitnessLevels) (l.id, l.label)], _level, (v) => _level = v),
      label('Days a week'),
      chips([for (final n in const [2, 3, 4, 5, 6, 7]) (n, '$n')], _days, (v) => _days = v),
      label('Minutes a workout'),
      chips([for (final m in sessionMinutes) (m, '$m')], _minutes, (v) => _minutes = v),
      label('By when?'),
      chips(_byWhen, _by, (v) => _by = v),
      const SizedBox(height: 16),
      Row(children: [
        FilledButton(onPressed: _saving || _category == null ? null : _save, child: Text(_saving ? 'Building…' : widget.current != null ? 'Update my plan' : 'Build my plan')),
        if (widget.onCancel != null) TextButton(onPressed: widget.onCancel, child: const Text('Cancel')),
      ]),
    ]);
  }
}

/// One line about today's workout, opening the full plan.
class WorkoutStrip extends StatefulWidget {
  const WorkoutStrip({super.key});
  @override
  State<WorkoutStrip> createState() => _WorkoutStripState();
}

class _WorkoutStripState extends State<WorkoutStrip> {
  ({FitnessGoal goal, Set<String> done})? _f;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final f = await loadFitness();
      if (!mounted) return;
      setState(() {
        _f = f;
        _loaded = true;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final p = context.pal;
    final today = todayIso();
    IconData icon = Icons.fitness_center;
    Color iconColor = p.accent;
    String text, action;
    bool strong = false;
    final f = _f;
    if (f == null) {
      text = 'Set a fitness goal and get a simple workout plan';
      action = 'Start';
    } else {
      final s = sessionFor(f.goal, today);
      if (s != null) {
        final done = f.done.contains(today);
        icon = done ? Icons.check_circle : Icons.fitness_center;
        iconColor = done ? p.good : p.accent;
        text = done ? "Today's workout is done" : "Today's ${f.goal.place == 'gym' ? 'gym' : 'home'} workout: ${s.main.length} exercises · ${f.goal.minutes} min";
        strong = !done;
        action = done ? 'See plan' : 'Start';
      } else {
        final next = nextSession(f.goal, today);
        iconColor = p.muted;
        text = today.compareTo(f.goal.endDate) > 0
            ? 'Your fitness plan has ended. Set a new goal'
            : 'Rest day. Next workout ${next == null ? 'soon' : next.date == addDays(today, 1) ? 'tomorrow' : shortDate(next.date)}';
        action = 'Plan';
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: p.surface2.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FitnessScreen()));
            _load();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: TextStyle(color: f == null ? p.muted : p.text, fontSize: 13, fontWeight: strong ? FontWeight.w600 : FontWeight.normal))),
              Text(action, style: TextStyle(color: p.accent, fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Tick off (or undo) the workout planned for a past day, for History.
class WorkoutDay extends StatefulWidget {
  const WorkoutDay({super.key, required this.date});
  final String date;
  @override
  State<WorkoutDay> createState() => _WorkoutDayState();
}

class _WorkoutDayState extends State<WorkoutDay> {
  ({FitnessGoal goal, Set<String> done})? _f;

  @override
  void initState() {
    super.initState();
    loadFitness().then((f) {
      if (mounted) setState(() => _f = f);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final f = _f;
    final s = f == null ? null : sessionFor(f.goal, widget.date);
    if (f == null || s == null) return const SizedBox.shrink();
    final p = context.pal;
    final done = f.done.contains(widget.date);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        onTap: () async {
          if (await attempt(context, () => setWorkoutDone(f.goal.id, widget.date, !done), done: !done ? 'Workout marked as done' : null)) {
            setState(() => done ? f.done.remove(widget.date) : f.done.add(widget.date));
          }
        },
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 26,
            height: 26,
            decoration: BoxDecoration(shape: BoxShape.circle, color: done ? p.good : Colors.transparent, border: Border.all(color: done ? p.good : p.border, width: 2)),
            child: Icon(done ? Icons.check : Icons.fitness_center, size: 14, color: done ? Colors.white : p.muted),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text('${done ? 'Workout done' : 'Planned workout'} · ${s.main.length} exercises · ${f.goal.minutes} min', style: TextStyle(color: p.text, fontSize: 14))),
        ]),
      ),
    );
  }
}
