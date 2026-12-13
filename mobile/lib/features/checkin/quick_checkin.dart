import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../cairn/cairn_calc.dart';
import '../cairn/cairn_moment.dart';
import '../habits/habits_store.dart';
import '../insights/cross_life.dart';
import '../money/money_store.dart';
import 'checkin_screen.dart';

/// Quick amounts to add to today's spending, by currency.
List<int> spendPresets(String currency) => switch (currency) {
      'INR' || 'PKR' || 'LKR' || 'NPR' || 'BDT' => const [50, 100, 200, 500],
      'JPY' || 'KRW' || 'IDR' || 'VND' => const [500, 1000, 2000, 5000],
      _ => const [5, 10, 20, 50],
    };

/// The categories offered in the quick check-in; anything else is "Other".
const quickCategories = ['Food', 'Shopping', 'Travel', 'Bills', 'Entertainment', 'Other'];

/// What a quick check-in changed, so only that is saved.
class QuickCheckin {
  QuickCheckin({this.ratings, this.spend, this.category, this.habits = const {}});

  /// Mood and energy, when either changed (a value can be cleared to null).
  final ({int? mood, int? energy})? ratings;
  final num? spend;
  final String? category;

  /// Habit id → ticked (true) or unticked (false).
  final Map<String, bool> habits;

  bool get isEmpty => ratings == null && (spend ?? 0) <= 0 && habits.isEmpty;
}

/// Mood, energy, today's spending and habits on one screen: a check-in in
/// about ten seconds. Returns true when something was saved.
Future<bool?> showQuickCheckin(BuildContext context, {required HabitsStore habits, required MoneyStore money}) => showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => QuickCheckinSheet(habits: habits, money: money),
    );

class QuickCheckinSheet extends StatefulWidget {
  const QuickCheckinSheet({super.key, required this.habits, required this.money});
  final HabitsStore habits;
  final MoneyStore money;
  @override
  State<QuickCheckinSheet> createState() => _QuickCheckinSheetState();
}

class _QuickCheckinSheetState extends State<QuickCheckinSheet> {
  final _clock = Stopwatch()..start();
  final _today = todayIso();
  final _amount = TextEditingController();
  int? _mood, _energy, _mood0, _energy0;
  String? _category;
  final _ticked = <String, bool>{};
  bool _loaded = false, _busy = false;

  @override
  void initState() {
    super.initState();
    Api.instance.entry(_today).then((e) {
      if (!mounted) return;
      setState(() {
        _mood = _mood0 = e.rating('mood');
        _energy = _energy0 = e.rating('energy');
        _loaded = true;
      });
    }).catchError((Object _) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  List<Habit> get _due => widget.habits.dueOn(_today);

  bool _doneNow(Habit h) => _ticked[h.id] ?? widget.habits.logFor(h.id, _today)?.status == 'done';

  num? get _spend => num.tryParse(_amount.text.trim().replaceAll(',', ''));

  void _addSpend(int n) {
    final now = _spend ?? 0;
    final next = now + n;
    _amount.text = next == next.roundToDouble() ? '${next.round()}' : next.toStringAsFixed(2);
    setState(() {});
  }

  QuickCheckin get _changes => QuickCheckin(
        ratings: _mood != _mood0 || _energy != _energy0 ? (mood: _mood, energy: _energy) : null,
        spend: _spend,
        category: _category,
        habits: {
          for (final e in _ticked.entries)
            if (e.value != (widget.habits.logFor(e.key, _today)?.status == 'done')) e.key: e.value,
        },
      );

  Future<void> _save() async {
    final c = _changes;
    final spend = c.spend;
    if (_amount.text.trim().isNotEmpty && (spend == null || spend <= 0 || spend > 100000000)) return toast(context, 'Enter an amount like 250 or 99.50');
    if (c.isEmpty) {
      if (_mood == null && _energy == null) return toast(context, 'Tap your mood to check in');
      return Navigator.pop(context, false);
    }
    setState(() => _busy = true);
    final stonesBefore = cairnDay(widget.habits.habits, widget.habits.logs, _today, _today);
    final failed = <String>[];
    final api = Api.instance;
    final r = c.ratings;
    if (r != null) {
      try {
        await api.saveEntry(_today, {'mood': r.mood, 'energy': r.energy});
      } catch (_) {
        failed.add('mood');
      }
    }
    if (spend != null && spend > 0) {
      try {
        final accounts = widget.money.accounts.isNotEmpty ? widget.money.accounts : await api.accounts();
        final account = accounts.isNotEmpty ? accounts.first.id : (await api.addAccount('Cash', 'cash')).id;
        await api.addTransaction(type: 'expense', amount: spend, date: _today, accountId: account, category: c.category ?? 'Other', description: 'Quick check-in');
      } catch (_) {
        failed.add('spending');
      }
    }
    for (final e in c.habits.entries) {
      final h = widget.habits.habits.where((h) => h.id == e.key).firstOrNull;
      if (h == null) continue;
      try {
        await widget.habits.setStatus(h, _today, e.value ? 'done' : null, value: e.value ? h.goalValue : null);
      } catch (_) {
        failed.add(h.name);
      }
    }
    clearLifeLinks();
    if (!mounted) return;
    setState(() => _busy = false);
    if (failed.isNotEmpty) return toast(context, "Couldn't save ${failed.join(', ')}. Please try again.");
    final secs = (_clock.elapsedMilliseconds / 1000).round();
    final stonesAfter = cairnDay(widget.habits.habits, widget.habits.logs, _today, _today);
    if (stonesAfter.stones.length > stonesBefore.stones.length) {
      await showCairnDrop(context, before: stonesBefore, after: stonesAfter);
      if (!mounted) return;
    }
    toast(context, 'Checked in${secs > 0 && secs <= 60 ? ' in $secs seconds' : ''} ✨');
    Navigator.pop(context, true);
  }

  Future<void> _full() async {
    final nav = Navigator.of(context);
    nav.pop(false);
    await nav.push<bool>(MaterialPageRoute(builder: (_) => CheckinScreen(date: _today)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final showMoney = Prefs.shows('money');
    final showHabits = Prefs.shows('habits');
    final due = showHabits ? _due : const <Habit>[];
    final spentSoFar = widget.money.month == monthStart(_today) ? widget.money.spentOn(_today) : 0;
    final currency = widget.money.currency;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('10-second check-in', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.text)),
                Text('Tap what fits. Skip anything.', style: TextStyle(color: p.muted, fontSize: 13)),
              ]),
            ),
            TextButton(onPressed: _busy ? null : _full, child: const Text('Full check-in')),
          ]),
          const SizedBox(height: 10),
          if (!_loaded)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else ...[
            RatingRow(label: 'Mood', value: _mood, faces: const ['😞', '🙁', '😐', '🙂', '😄'], onChanged: (v) => setState(() => _mood = v)),
            RatingRow(label: 'Energy', value: _energy, faces: const ['🪫', '😴', '😐', '⚡', '🚀'], onChanged: (v) => setState(() => _energy = v)),
            if (showMoney) ...[
              const SizedBox(height: 14),
              _Label('💸 Spent today', trailing: spentSoFar > 0 ? '${formatMoney(spentSoFar, currency)} logged so far' : null),
              const SizedBox(height: 6),
              Row(children: [
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.text),
                    decoration: const InputDecoration(hintText: 'Amount', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final n in spendPresets(currency))
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('+${formatMoney(n, currency)}'),
                        onPressed: () => _addSpend(n),
                      ),
                  ]),
                ),
              ]),
              if ((_spend ?? 0) > 0) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final c in quickCategories)
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(c),
                      selected: _category == c,
                      onSelected: (s) => setState(() => _category = s ? c : null),
                    ),
                ]),
              ],
            ],
            if (due.isNotEmpty) ...[
              const SizedBox(height: 14),
              _Label('✅ Habits today', trailing: '${due.where(_doneNow).length} of ${due.length}'),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final h in due)
                  FilterChip(
                    label: Text('${h.emoji ?? ''}${h.emoji == null ? '' : ' '}${h.name}'),
                    selected: _doneNow(h),
                    onSelected: (v) => setState(() => _ticked[h.id] = v),
                  ),
              ]),
            ],
            const SizedBox(height: 18),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Done')),
            const SizedBox(height: 6),
            Text('Sleep, journal and more are in the full check-in. Only you can see this.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 11)),
          ],
        ]),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.trailing});
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(children: [
      Expanded(child: Text(text, style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
      if (trailing != null) Text(trailing!, style: TextStyle(color: p.muted, fontSize: 12)),
    ]);
  }
}
