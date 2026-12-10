import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../capture/capture_screen.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import '../checkin/checkin_screen.dart';
import '../habits/habits_screen.dart';
import '../habits/habits_store.dart';
import '../money/money_store.dart';
import '../quicklog/quicklog_card.dart';
import 'coming_up.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.habits, required this.money});
  final HabitsStore habits;
  final MoneyStore money;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Profile? _profile;
  DailyEntry? _today;
  DailyEntry? _yesterday;
  List<Task> _tasks = [];
  final _newTask = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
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
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Future<void> _refreshAll() => Future.wait([_load(), widget.habits.load(), widget.money.load()]);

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
    if (saved == true) _load();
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
          subtitle: longDate(t),
          trailing: IconButton.filledTonal(
            tooltip: 'Search and capture',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CaptureScreen())),
            icon: const Icon(Icons.search),
          ),
        ),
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
        const SizedBox(height: 12),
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
      onTap: _openCheckin,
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
            Text(done ? 'Checked in today' : 'Evening check-in', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
            Text(
              done ? [if (mood != null) 'Mood $mood/5', if (e!.rating('energy') != null) 'Energy ${e.rating('energy')}/5', 'Tap to edit'].join(' · ') : 'About a minute: mood, sleep and a short reflection',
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
