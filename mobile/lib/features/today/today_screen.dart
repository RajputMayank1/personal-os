import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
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
import '../fitness/fitness_screen.dart';
import '../habits/habits_screen.dart';
import '../habits/habits_store.dart';
import '../insights/cross_life.dart';
import '../insights/cross_life_card.dart';
import '../insights/insights_screen.dart';
import '../memories/memories_card.dart';
import '../money/money_store.dart';
import '../quicklog/quicklog_card.dart';
import '../streaks/streaks.dart';
import 'coming_up.dart';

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
  final _newTask = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_load);
    _newTask.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final t = todayIso();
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
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _loadStreak() async {
    final t = todayIso();
    final since = addDays(t, -400);
    try {
      final r = await Future.wait([
        Rows.instance.list('daily_entries', gteColumn: 'entry_date', gteValue: since),
        Rows.instance.list('checkin_freezes', gteColumn: 'freeze_date', gteValue: since),
      ]);
      final logged = {for (final e in r[0]) if (hasCheckin(e)) '${e['entry_date']}'};
      final frozen = {for (final f in r[1]) '${f['freeze_date']}'};
      if (mounted) setState(() => _streak = checkinStreak(logged, frozen, t, checkinFreezes()));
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

  String get _greeting {
    final h = AppClock.now().hour;
    final name = _profile?.name.split(' ').first ?? '';
    final hello = h < 5 ? 'Good night' : h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
    return name.isEmpty ? hello : '$hello, $name';
  }

  Future<void> _water(int ml) async {
    try {
      final total = await Api.instance.addWater(todayIso(), ml);
      setState(() => _today?.values['water_ml'] = total);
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
    if (saved == true) {
      clearLifeLinks();
      _load();
    }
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
          title: _greeting,
          subtitle: '${longDate(t)}${(_streak?.streak ?? 0) > 0 ? ' · ${_streak!.streak}-day check-in streak' : ''}',
          trailing: IconButton.filledTonal(
            tooltip: 'Search and capture',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CaptureScreen())),
            icon: const Icon(Icons.search),
          ),
        ),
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
        _checkinCard(p),
        LifeLinkToday(link: _link, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InsightsScreen()))),
        MemoriesCard(habits: widget.habits, moodToday: _today?.rating('mood'), moodYesterday: _yesterday?.rating('mood'), onCheckin: _openCheckin),
        const SizedBox(height: 12),
        CoachAdjustCard(key: ValueKey('adjust-$_stripKey'), onChanged: _refreshAll),
        QuickLogCard(habits: widget.habits, onSaved: _refreshAll),
        const SizedBox(height: 12),
        _tasksCard(p),
        ComingUp(currency: widget.money.currency),
        if (Prefs.shows('habits')) ...[const SizedBox(height: 12), TodayHabits(store: widget.habits)],
        if (Prefs.shows('health')) ...[const SizedBox(height: 12), _bodyCard(p)],
        if (Prefs.shows('money')) ...[const SizedBox(height: 12), _moneyCard(p)],
      ]),
    );
  }

  Widget _checkinCard(Palette p) {
    final e = _today;
    final done = e?.hasCheckin ?? false;
    const faces = ['😞', '🙁', '😐', '🙂', '😄'];
    final mood = e?.rating('mood');
    return GlassCard(
      onTap: _openQuick,
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(colors: [p.accent, p.accent2]),
          ),
          child: Text(mood != null ? faces[mood - 1] : '🌙', style: const TextStyle(fontSize: 22)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(done ? 'Checked in today' : '10-second check-in', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
            Text(
              done ? [if (mood != null) 'Mood $mood/5', if (e!.rating('energy') != null) 'Energy ${e.rating('energy')}/5', 'Tap to edit'].join(' · ') : 'Mood, energy, spending and habits in a few taps',
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
          ]),
        ),
        Icon(Icons.chevron_right, color: p.muted),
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

  Widget _bodyCard(Palette p) {
    final water = _today?.waterMl ?? 0;
    final steps = _today?.steps;
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('Water & steps'),
        Row(children: [
          Expanded(child: Stat(label: 'Water', value: '${(water / 1000).toStringAsFixed(water % 1000 == 0 ? 0 : 2)} L')),
          Expanded(child: Stat(label: 'Steps', value: steps == null ? '—' : '$steps')),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          ActionChip(avatar: const Text('💧'), label: const Text('+1 glass'), onPressed: () => _water(250)),
          ActionChip(avatar: const Text('🍶'), label: const Text('+500 ml'), onPressed: () => _water(500)),
          if (water > 0) ActionChip(label: const Text('Undo'), onPressed: () => _water(-250)),
        ]),
        WorkoutStrip(key: ValueKey(_stripKey)),
      ]),
    );
  }

  Widget _moneyCard(Palette p) => ListenableBuilder(
        listenable: widget.money,
        builder: (context, _) {
          final m = widget.money;
          final cur = m.month == monthStart(todayIso());
          return GlassCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardTitle('Money'),
              Row(children: [
                Expanded(child: Stat(label: 'Spent today', value: cur ? formatMoney(m.spentOn(todayIso()), m.currency) : '—')),
                Expanded(child: Stat(label: 'This month', value: cur ? formatMoney(m.spent, m.currency) : '—')),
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
