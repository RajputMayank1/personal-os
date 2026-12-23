import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/home_widgets.dart';
import '../../core/money.dart';
import '../../core/nav.dart';
import '../../core/prefs.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import '../capture/capture_screen.dart';
import '../checkin/checkin_screen.dart';
import '../checkin/quick_checkin.dart';
import '../coach/coach_adjust_card.dart';
import '../coach/coach_data.dart';
import '../coach/coach_screen.dart';
import '../fitness/fitness_screen.dart';
import '../habits/habits_screen.dart';
import '../habits/habits_store.dart';
import '../insights/cross_life.dart';
import '../insights/cross_life_card.dart';
import '../insights/insights_screen.dart';
import '../memories/memories_card.dart';
import '../money/money_store.dart';
import '../quicklog/quicklog_card.dart';
import '../rewards/day_hero.dart';
import '../rewards/day_summary_screen.dart';
import '../rewards/rewards_store.dart';
import '../rhythm/rhythm_screen.dart';
import '../streaks/streaks.dart';
import 'body_bento.dart';
import 'coming_up.dart';
import 'day_progress.dart';
import 'featured_spaces.dart';
import 'home_spaces.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.habits, required this.money, this.refresh});
  final HabitsStore habits;
  final MoneyStore money;

  /// Fires when something outside this screen changed today (a check-in from a widget).
  final Listenable? refresh;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Profile? _profile;
  DailyEntry? _today;
  DailyEntry? _yesterday;
  List<Task> _tasks = [];
  CheckinStreak? _streak;
  bool _freezeHidden = false;
  LifeLink? _link;
  int? _life;
  int? _lifeDiff;
  Timer? _rewardsSoon;
  final _newTask = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_load);
    widget.habits.addListener(_onHabits);
    _load();
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_load);
    widget.habits.removeListener(_onHabits);
    _rewardsSoon?.cancel();
    _newTask.dispose();
    super.dispose();
  }

  /// A habit ticked here or on the Log tab: goals and XP follow shortly.
  void _onHabits() {
    _rewardsSoon?.cancel();
    _rewardsSoon = Timer(const Duration(milliseconds: 500), _loadRewards);
  }

  Future<void> _loadRewards() async {
    try {
      await RewardsStore.instance.refresh(widget.habits, tasks: _tasks);
      _syncExtras();
    } catch (_) {}
  }

  Future<void> _loadLife() async {
    try {
      final (weeks, _) = await loadWeekScores(weeks: 2);
      if (!mounted) return;
      final now = weeks.last.score, before = weeks.first.score;
      setState(() {
        _life = now;
        _lifeDiff = now == null || before == null ? null : now - before;
      });
      _syncExtras();
    } catch (_) {}
  }

  /// Hands the home-screen widgets what only Today knows.
  void _syncExtras() {
    final r = RewardsStore.instance.last;
    HomeWidgets.setExtras(
      HomeWidgets.extras(
        date: todayIso(),
        rewards: r,
        lifeScore: _life,
        streak: _streak?.streak,
        tasks: _tasks,
        waterMl: _today?.waterMl,
        waterGoal: r?.goalsSet.waterMl,
      ),
      widget.habits,
      widget.money,
    );
  }

  Future<void> _load() async {
    final t = todayIso();
    if (_error != null) setState(() => _error = null);
    try {
      final api = Api.instance;
      final r = await Future.wait([api.profile(), api.entry(t), api.entry(addDays(t, -1)), api.topTasks(t)]);
      if (!mounted) return;
      setState(() {
        _profile = r[0] as Profile;
        _today = r[1] as DailyEntry;
        _yesterday = r[2] as DailyEntry;
        _tasks = r[3] as List<Task>;
      });
      _loadStreak();
      _loadLink();
      _loadRewards();
      _loadLife();
    } catch (e) {
      if (!mounted) return;
      if (_profile == null) return setState(() => _error = e);
      toast(context, "Couldn't refresh. Pull down to try again.");
    }
  }

  Future<void> _loadStreak() async {
    try {
      final s = await loadCheckinStreak();
      if (mounted) setState(() => _streak = s);
      _syncExtras();
    } catch (_) {}
  }

  Future<void> _loadLink() async {
    try {
      final l = (await loadLifeLinks()).top;
      if (mounted) setState(() => _link = l);
    } catch (_) {}
  }

  Future<void> _freeze(CheckinStreak s) async {
    final ok = await attempt(context, () => Rows.instance.insert('checkin_freezes', {'freeze_date': s.freezable}), done: 'Streak frozen ❄️ ${s.saves} ${s.saves == 1 ? 'day' : 'days'} and counting');
    if (ok) {
      setState(() => _freezeHidden = true);
      _loadStreak();
    }
  }

  String _short(String d) {
    final x = parseIso(d);
    return '${x.day} ${monthNames[x.month - 1].substring(0, 3)}';
  }

  Widget _snow(Widget child) {
    const sky = Color(0xFF0EA5E9);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(color: sky.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18), border: Border.all(color: sky.withValues(alpha: 0.3))),
      child: Row(children: [const Icon(Icons.ac_unit, color: sky, size: 18), const SizedBox(width: 10), Expanded(child: child)]),
    );
  }

  Future<void> _refreshAll() {
    setState(() => _stripKey++);
    return Future.wait([_load(), widget.habits.load(), widget.money.load()]);
  }

  int _stripKey = 0;

  /// The day couldn't be loaded at all (offline at launch): say so rather than show zeros as if they were real.
  Object? _error;

  String get _greeting {
    final h = AppClock.now().hour;
    final name = _profile?.name.split(' ').first ?? '';
    final hello = h < 5 ? 'Up late' : h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
    return name.isEmpty ? hello : '$hello, $name';
  }

  Future<void> _water(int ml) async {
    try {
      final total = await Api.instance.addWater(todayIso(), ml);
      setState(() => _today?.values['water_ml'] = total);
      _syncExtras();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _addTask() async {
    final title = _newTask.text.trim();
    if (title.isEmpty) return;
    try {
      await Api.instance.addTopTask(title.length > 200 ? title.substring(0, 200) : title, todayIso());
      _newTask.clear();
      await _load();
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _openCheckin() async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckinScreen(date: todayIso())));
    if (saved != true || !mounted) return;
    clearLifeLinks();
    await _load();
    if (mounted) await showDaySummary(context, widget.habits);
    _load();
  }

  /// Not checked in yet: the 10-second version. Already in: edit the full one.
  Future<void> _openQuick() async {
    if (_today?.hasCheckin ?? false) return _openCheckin();
    final saved = await showQuickCheckin(context, habits: widget.habits, money: widget.money);
    if (saved == true) widget.money.load();
    _load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: Prefs.hidden, builder: (context, _, _) => _build(context));

  Widget _build(BuildContext context) {
    final p = context.pal;
    final t = todayIso();
    final focus = _yesterday?.text('top_focus');
    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
        PageHeader(
          kicker: 'YOUR DAY',
          title: _greeting,
          subtitle: longDate(t),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if ((_streak?.streak ?? 0) > 0) ...[
              Semantics(label: '${_streak!.streak}-day check-in streak', excludeSemantics: true, child: StreakPill(text: '🔥 ${_streak!.streak}d')),
              const SizedBox(width: 8),
            ],
            IconButton.filledTonal(
              tooltip: 'Search and capture',
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CaptureScreen())),
              icon: const Icon(Icons.search),
            ),
          ]),
        ),
        if (_error != null) ...[LoadError(error: _error, onRetry: _refreshAll), const SizedBox(height: 12)],
        ValueListenableBuilder(
          valueListenable: streakSaved,
          builder: (context, saved, _) => saved == null || !saved.any
              ? const SizedBox.shrink()
              : Padding(padding: const EdgeInsets.only(bottom: 12), child: _snow(Text(saved.message, style: TextStyle(color: p.text, fontSize: 13)))),
        ),
        if (_streak?.freezable != null && !_freezeHidden) ...[
          _snow(Row(children: [
            Expanded(
              child: Text(
                'No check-in on ${_short(_streak!.freezable!)}. A freeze keeps your ${_streak!.saves}-day streak (${_streak!.left} left this month${!Pro.pro && _streak!.left <= 1 ? ', Pro has more' : ''}).',
                style: TextStyle(color: p.text, fontSize: 13),
              ),
            ),
            TextButton(onPressed: () => _freeze(_streak!), child: const Text('Use a freeze')),
            IconButton(visualDensity: VisualDensity.compact, onPressed: () => setState(() => _freezeHidden = true), icon: Icon(Icons.close, size: 18, color: p.muted)),
          ])),
          const SizedBox(height: 12),
        ],
        if (focus != null && focus.isNotEmpty) ...[
          GlassCard(
            child: Row(children: [
              const Text('🎯', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text("Yesterday's focus for today", style: TextStyle(color: p.muted, fontSize: 12)),
                  Text(focus, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        DayProgressHero(habits: widget.habits, tasks: _tasks, checkedIn: _today?.hasCheckin ?? false, onCheckin: _openQuick, onHabits: () => tabRequest.value = 'habits'),
        const SizedBox(height: 12),
        _checkinCard(p),
        const SizedBox(height: 12),
        DayHero(
          lifeScore: _life,
          lifeDiff: _lifeDiff,
          onScore: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoachScreen())),
          onChanged: _loadRewards,
        ),
        if (Prefs.shows('health')) ...[const SizedBox(height: 12), _bodyCard(p)],
        const RhythmCard(),
        const SizedBox(height: 8),
        FeaturedSpaces(key: ValueKey('featured-$_stripKey')),
        const SizedBox(height: 8),
        HomeSpacesGrid(money: widget.money),
        const SizedBox(height: 20),
        LifeLinkToday(link: _link, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen()))),
        MemoriesCard(habits: widget.habits, moodToday: _today?.rating('mood'), moodYesterday: _yesterday?.rating('mood'), onCheckin: _openCheckin),
        const SizedBox(height: 12),
        CoachAdjustCard(key: ValueKey('adjust-$_stripKey'), onChanged: _refreshAll),
        QuickLogCard(habits: widget.habits, onSaved: _refreshAll),
        const SizedBox(height: 12),
        _tasksCard(p),
        const SizedBox(height: 8),
        TodayGlance(habits: widget.habits, money: widget.money, today: _today),
        ComingUp(currency: widget.money.currency),
        if (Prefs.shows('habits')) ...[const SizedBox(height: 12), TodayHabits(store: widget.habits)],
        if (Prefs.shows('money')) ...[const SizedBox(height: 12), _moneyCard(p)],
      ]),
    );
  }

  Widget _checkinCard(Palette p) {
    final e = _today;
    final done = e?.hasCheckin ?? false;
    const faces = ['😞', '🙁', '😐', '🙂', '😄'];
    final mood = e?.rating('mood');
    final icon = Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(colors: [p.accent, p.accent2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: [BoxShadow(color: p.accent.withValues(alpha: 0.32), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Text(mood != null ? faces[mood - 1] : '🌙', style: const TextStyle(fontSize: 22)),
    );
    if (done) {
      // Checked in: one calm row.
      return GlassCard(
        onTap: _openQuick,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Checked in ✓', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              Text(
                [if (mood != null) 'Mood $mood/5', if (e!.rating('energy') != null) 'Energy ${e.rating('energy')}/5', 'Edit or go deeper'].join(' · '),
                style: TextStyle(color: p.muted, fontSize: 12, fontFeatures: AppType.tabular),
              ),
            ]),
          ),
          Icon(Icons.chevron_right, color: p.muted),
        ]),
      );
    }
    return HeroGlassCard(
      onTap: _openQuick,
      child: Row(children: [
        icon,
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('10-second check-in', style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 2),
            Text('Mood, energy, spending and habits in a few taps', style: TextStyle(color: p.muted, fontSize: 13)),
          ]),
        ),
        const SizedBox(width: 8),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999))),
          onPressed: _openQuick,
          child: const Text('Start'),
        ),
      ]),
    );
  }

  Widget _tasksCard(Palette p) => GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle('Top 3 today', trailing: Text('${_tasks.where((x) => x.done).length}/${_tasks.length}', style: TextStyle(color: p.muted))),
          for (final task in _tasks)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: task.done,
              title: Text(task.title, style: TextStyle(color: task.done ? p.muted : p.text, decoration: task.done ? TextDecoration.lineThrough : null)),
              onChanged: (v) async {
                try {
                  await Api.instance.setTaskDone(task.id, v ?? false);
                  _load();
                } catch (e) {
                  if (mounted) toast(context, friendlyError(e));
                }
              },
            ),
          if (_tasks.length < 3)
            TextField(
              controller: _newTask,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _addTask(),
              decoration: InputDecoration(hintText: 'Add one of today\'s top 3', suffixIcon: IconButton(icon: const Icon(Icons.add), onPressed: _addTask)),
            ),
        ]),
      );

  Widget _bodyCard(Palette p) => BodyBento(
        today: _today,
        onWater: _water,
        onSleep: _openCheckin,
        onCoach: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CoachScreen())),
        extra: WorkoutStrip(key: ValueKey(_stripKey)),
      );

  Widget _moneyCard(Palette p) => ListenableBuilder(
        listenable: widget.money,
        builder: (context, _) {
          final m = widget.money;
          final cur = m.month == monthStart(todayIso());
          return GlassCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardTitle('Money this month'),
              Row(children: [
                Expanded(child: Stat(label: 'Spent', value: cur ? formatMoney(m.spent, m.currency) : '—')),
                Expanded(child: Stat(label: 'Net', value: cur ? formatMoney(m.net, m.currency) : '—', color: m.net < 0 ? p.bad : p.good)),
              ]),
              for (final b in m.budgets.where((b) => m.spentFor(b) / b.limit >= 0.8))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${m.spentFor(b) >= b.limit ? '⚠️ Over' : '⏳ Close to'} the ${b.category ?? 'overall'} budget: ${formatMoney(m.spentFor(b), m.currency)} of ${formatMoney(b.limit, m.currency)}',
                    style: TextStyle(color: m.spentFor(b) >= b.limit ? p.bad : p.warn, fontSize: 13),
                  ),
                ),
            ]),
          );
        },
      );
}
