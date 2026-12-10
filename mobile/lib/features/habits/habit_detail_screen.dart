import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import 'challenges_screen.dart';
import 'habit_calc.dart';
import 'habit_colors.dart';
import 'habit_sheet_screen.dart';
import 'habits_screen.dart';
import 'habits_store.dart';
import 'sheet_calc.dart';

/// One habit: streak, totals, a month calendar you can fix days on, and the
/// money it has saved. The website's /habits/[id].
class HabitDetailScreen extends StatefulWidget {
  const HabitDetailScreen({super.key, required this.habit, required this.store});
  final Habit habit;
  final HabitsStore store;
  @override
  State<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends State<HabitDetailScreen> {
  Map<String, HabitLog> _logs = {};
  bool _loading = true;
  late String _month = todayIso().substring(0, 7);
  String _currency = 'INR';
  Habit get h => widget.store.habits.where((x) => x.id == widget.habit.id).firstOrNull ?? widget.habit;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([Rows.instance.list('habit_logs', eq: {'habit_id': widget.habit.id}, order: 'log_date'), Api.instance.profile()]);
      if (!mounted) return;
      setState(() {
        _logs = {for (final l in (r[0] as List<Map<String, dynamic>>)) '${l['log_date']}': HabitLog.fromRow(l)};
        _currency = (r[1] as Profile).currency;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(String d) async {
    final done = _logs[d]?.status == 'done';
    final before = _logs[d];
    setState(() => done ? _logs.remove(d) : _logs[d] = HabitLog(habitId: h.id, date: d, status: 'done'));
    try {
      await widget.store.setStatus(h, d, done ? null : 'done');
    } catch (e) {
      setState(() => before == null ? _logs.remove(d) : _logs[d] = before);
      if (mounted) toast(context, friendlyError(e));
    }
  }

  String _shiftMonth(int n) {
    final y = int.parse(_month.substring(0, 4)), m = int.parse(_month.substring(5, 7));
    final d = DateTime.utc(y, m + n, 1);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final color = habitColor(h.color, p.accent);
    final streak = currentStreak(h, _logs, today);
    final best = bestStreak(h, _logs, today);
    final all = habitTotals(h, _logs, h.startDate, today, today);
    final monthEnd = addDays('${_shiftMonth(1)}-01', -1);
    final inMonth = habitTotals(h, _logs, '$_month-01', monthEnd, today);
    final monthName = monthNames[int.parse(_month.substring(5, 7)) - 1];
    final unit = h.perWeek != null ? 'week' : 'day';
    final saved = (h.moneyPerDay ?? 0) * all.done;

    Widget tile(String emoji, String label, String value, Color tone) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(color: p.muted, fontSize: 11)),
              Text(value, style: TextStyle(color: p.text, fontSize: 22, fontWeight: FontWeight.w800)),
            ]),
          ),
        );

    return AreaPage(
      title: h.name,
      actions: [
        IconButton(tooltip: 'Edit', onPressed: () async {
          await showAddHabit(context, widget.store, edit: h);
          if (mounted) setState(() {});
        }, icon: const Icon(Icons.edit_outlined)),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 48), children: [
              Row(children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(18)),
                  child: Text(h.emoji ?? (h.kind == 'quit' ? '🚫' : '✨'), style: const TextStyle(fontSize: 28)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    [if (h.kind == 'quit') 'Quit', describeDays(h.days, h.perWeek), if (h.timeOfDay != 'any') timeOfDayLabels[h.timeOfDay] ?? '', if (h.goalValue != null) 'Goal ${h.goalValue} ${h.goalUnit ?? ''}'.trim()].join(' · '),
                    style: TextStyle(color: p.muted),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                tile('🔥', 'Current streak', '$streak', const Color(0xFFF97316)),
                const SizedBox(width: 8),
                tile('✅', h.kind == 'quit' ? 'Clean days' : 'Times done', '${all.done}', const Color(0xFF10B981)),
                const SizedBox(width: 8),
                tile('🎯', '$monthName rate', inMonth.rate == null ? '–' : '${inMonth.rate}%', const Color(0xFFF43F5E)),
              ]),
              const SizedBox(height: 12),
              GlassCard(child: _calendar(context, color, today)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  CircleAvatar(radius: 24, backgroundColor: color, child: const Icon(Icons.emoji_events, color: Colors.white)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (streak > 0) ...[
                        Text('YOU’RE ON A', style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                        Text('$streak $unit${streak == 1 ? '' : 's'} streak!', style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
                      ] else
                        Text('Tick it off today to start a new streak.', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                      Text('Best ever: $best · ${all.rate == null ? 'nothing due yet' : '${all.rate}% of due days since you started'}', style: TextStyle(color: p.muted, fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
              if ((h.moneyPerDay ?? 0) > 0) ...[
                const SizedBox(height: 12),
                GlassCard(
                  child: Row(children: [
                    const Text('🐷', style: TextStyle(fontSize: 32)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${formatMoney(saved.round(), _currency)} saved', style: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w800)),
                        Text(
                          '${formatMoney(h.moneyPerDay!.round(), _currency)} for each of ${all.done} day${all.done == 1 ? '' : 's'}. At this pace that’s ${formatMoney((h.moneyPerDay! * 365 * ((all.rate ?? 100) / 100)).round(), _currency)} a year.',
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ],
            ]),
    );
  }

  Widget _calendar(BuildContext context, Color color, String today) {
    final p = context.pal;
    final first = parseIso('$_month-01');
    final lead = (first.weekday + 6) % 7; // Monday first
    final count = DateTime.utc(first.year, first.month + 1, 0).day;
    final dates = [for (var i = 1; i <= count; i++) '$_month-${i.toString().padLeft(2, '0')}'];
    bool ok(String? d) => d != null && const {'done', 'freeze', 'pause'}.contains(_logs[d]?.status);
    final canNext = _shiftMonth(1).compareTo(today.substring(0, 7)) <= 0;
    return Column(children: [
      Row(children: [
        IconButton(onPressed: () => setState(() => _month = _shiftMonth(-1)), icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text(monthLabel('$_month-01'), textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w700))),
        IconButton(onPressed: canNext ? () => setState(() => _month = _shiftMonth(1)) : null, icon: const Icon(Icons.chevron_right)),
      ]),
      const SizedBox(height: 4),
      Row(children: [for (final w in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) Expanded(child: Text(w, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w600)))]),
      const SizedBox(height: 6),
      for (var row = 0; row * 7 < lead + count; row++)
        Row(children: [
          for (var col = 0; col < 7; col++)
            Expanded(child: () {
              final i = row * 7 + col - lead;
              if (i < 0 || i >= count) return const SizedBox(height: 40);
              final d = dates[i];
              final s = _logs[d]?.status;
              final due = h.isDue(d, weekdayBit(d));
              final future = d.compareTo(today) > 0;
              final before = d.compareTo(h.startDate) < 0;
              final done = s == 'done';
              final joinL = ok(d) && col > 0 && ok(i > 0 ? dates[i - 1] : null);
              final joinR = ok(d) && col < 6 && ok(i < count - 1 ? dates[i + 1] : null);
              final tappable = !future && !before && s != 'pause';
              return SizedBox(
                height: 40,
                child: Stack(alignment: Alignment.center, children: [
                  if (joinL || joinR)
                    Positioned(
                      left: joinL ? 0 : null,
                      right: joinR ? 0 : null,
                      top: 6,
                      bottom: 6,
                      width: joinL && joinR ? null : 22,
                      child: Container(color: color.withValues(alpha: 0.18)),
                    ),
                  GestureDetector(
                    onTap: tappable ? () => _toggle(d) : null,
                    child: Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: done ? color : s == 'freeze' ? const Color(0xFF0EA5E9).withValues(alpha: 0.22) : s == 'pause' ? p.surface2 : null,
                        border: d == today && !done
                            ? Border.all(color: p.accent.withValues(alpha: 0.6), width: 2)
                            : (s == null && due && !future && !before ? Border.all(color: p.border) : null),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                          color: done ? Colors.white : (future || before || !due) && s == null ? p.muted.withValues(alpha: 0.6) : p.text,
                          decoration: s == 'skip' ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                  ),
                ]),
              );
            }()),
        ]),
      const SizedBox(height: 8),
      Wrap(spacing: 12, children: [
        _legend(color, 'Done'),
        _legend(const Color(0xFF0EA5E9).withValues(alpha: 0.5), 'Freeze'),
        _legend(p.surface2, 'Paused'),
        Text('Tap a past day to fix it', style: TextStyle(color: p.muted, fontSize: 11)),
      ]),
    ]);
  }

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: context.pal.muted, fontSize: 11)),
      ]);
}

/// Links under the habit list: archived habits (and more as they arrive).
class HabitMoreLinks extends StatelessWidget {
  const HabitMoreLinks({super.key, required this.store});
  final HabitsStore store;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget link(IconData icon, String label, VoidCallback onTap) => ListTile(
          dense: true,
          leading: Icon(icon, color: p.accent),
          title: Text(label, style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
          trailing: Icon(Icons.chevron_right, color: p.muted),
          onTap: onTap,
        );
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: [
        link(Icons.emoji_events_outlined, 'Challenges', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChallengesScreen(store: store)))),
        link(Icons.table_chart_outlined, 'Habit sheet', () => Navigator.push(context, MaterialPageRoute(builder: (_) => HabitSheetScreen(store: store)))),
        link(Icons.ios_share, 'Share your setup', () async {
          final props = await loadProperties().catchError((_) => <HabitProperty>[]);
          if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => ShareSetupScreen(store: store, props: props)));
        }),
        link(Icons.download_outlined, 'Add a shared template', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ImportSetupScreen(store: store)))),
        link(Icons.inventory_2_outlined, 'Archived habits', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ArchivedHabitsScreen(store: store)))),
      ]),
    );
  }
}

class ArchivedHabitsScreen extends StatefulWidget {
  const ArchivedHabitsScreen({super.key, required this.store});
  final HabitsStore store;
  @override
  State<ArchivedHabitsScreen> createState() => _ArchivedHabitsScreenState();
}

class _ArchivedHabitsScreenState extends State<ArchivedHabitsScreen> with Loader {
  List<Map<String, dynamic>> _rows = [];

  @override
  Future<void> fetch() async => _rows = await Rows.instance.list('habits', eq: {'archived': true}, order: 'name');

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AreaPage(
      title: 'Archived habits',
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 48), children: [
              if (_rows.isEmpty) const EmptyState(emoji: '🗄️', title: 'Nothing archived', hint: 'Habits you archive keep their history and can come back here.'),
              if (_rows.isNotEmpty)
                GlassCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (final h in _rows)
                      ListTile(
                        leading: Text('${h['emoji'] ?? '•'}', style: const TextStyle(fontSize: 20)),
                        title: Text('${h['name']}', style: TextStyle(color: p.text)),
                        trailing: TextButton(
                          onPressed: () async {
                            if (await attempt(context, () => widget.store.restore('${h['id']}'), done: 'Restored')) reload();
                          },
                          child: const Text('Restore'),
                        ),
                      ),
                  ]),
                ),
            ]),
    );
  }
}
