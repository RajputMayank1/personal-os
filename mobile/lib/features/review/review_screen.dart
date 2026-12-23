import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../pro/pro_gate.dart';
import '../share/share_screen.dart';
import '../share/wrapped_screen.dart';
import 'month_extras.dart';
import 'review_calc.dart';

/// Weekly review and monthly report: how the period went against the one
/// before, best and toughest days, wins, habits, spending, and your own notes.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, this.mode = 'week'});
  final String mode; // week | month | year

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late String _mode = widget.mode;
  bool get _monthly => _mode != 'week';
  bool get _yearly => _mode == 'year';
  late String _end = todayIso();
  bool _loading = true;
  PeriodStats? _now, _before;
  List<Habit> _habits = [];
  String _currency = 'INR';
  final _notes = TextEditingController();
  String? _savedNotes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  (String, String) get _range {
    if (!_monthly) return (addDays(_end, -6), _end);
    if (_yearly) {
      final y = _end.substring(0, 4);
      final last = '$y-12-31';
      return ('$y-01-01', last.compareTo(todayIso()) > 0 ? todayIso() : last);
    }
    final from = monthStart(_end);
    final last = addDays(nextMonthStart(_end), -1);
    return (from, last.compareTo(todayIso()) > 0 ? todayIso() : last);
  }

  (String, String) get _prev {
    final (from, to) = _range;
    if (!_monthly) return (addDays(from, -7), addDays(from, -1));
    if (_yearly) {
      final y = int.parse(from.substring(0, 4)) - 1;
      return ('$y-01-01', '$y${to.substring(4)}');
    }
    final pEnd = addDays(from, -1);
    return (monthStart(pEnd), pEnd);
  }

  Object? _error;
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (from, to) = _range;
      final (pFrom, pTo) = _prev;
      final api = Api.instance;
      final r = await Future.wait([
        api.entries(pFrom, to),
        api.habits(),
        api.habitLogs(pFrom, to),
        api.transactions(pFrom, addDays(to, 1)), // the end date is not included
        api.timeEntries(_local(pFrom)),
        api.profile(),
        if (!_monthly) Rows.instance.list('weekly_reviews', eq: {'week_end': to}) else Future.value(<Map<String, dynamic>>[]),
      ]);
      _habits = r[1] as List<Habit>;
      PeriodStats calc(String f, String t) => periodStats(
            from: f,
            to: t,
            entries: r[0] as List<DailyEntry>,
            habits: _habits,
            logs: r[2] as List<HabitLog>,
            txns: r[3] as List<Txn>,
            time: r[4] as List<TimeEntry>,
          );
      _now = calc(from, to);
      _before = calc(pFrom, pTo);
      _currency = (r[5] as Profile).currency;
      final saved = r[6] as List<Map<String, dynamic>>;
      _savedNotes = saved.isEmpty ? null : saved.first['body'] as String?;
      _notes.text = _savedNotes ?? '';
    } catch (e) {
      _error = e; // not the last period's numbers under this one's dates
    }
    if (mounted) setState(() => _loading = false);
  }

  void _move(int dir) {
    if (_yearly) {
      final y = int.parse(_end.substring(0, 4)) + dir;
      _end = '$y-12-31';
    } else if (_monthly) {
      final s = monthStart(_end);
      _end = dir < 0 ? addDays(s, -1) : addDays(nextMonthStart(nextMonthStart(s)), -1);
    } else {
      _end = addDays(_end, 7 * dir);
    }
    if (_end.compareTo(todayIso()) > 0) _end = todayIso();
    _load();
  }

  bool _writing = false;

  /// The AI's short write-up of the week, saved in the same place as your notes.
  Future<void> _writeAi() async {
    if (!requirePro(context, 'ai')) return;
    setState(() => _writing = true);
    final r = await Server.call('review', {'end': _range.$2});
    if (!mounted) return;
    setState(() => _writing = false);
    if (r['ok'] == true) {
      final saved = await Rows.instance.list('weekly_reviews', eq: {'week_end': _range.$2});
      if (!mounted) return;
      setState(() {
        _savedNotes = saved.isEmpty ? null : saved.first['body'] as String?;
        _notes.text = _savedNotes ?? '';
      });
    } else {
      toast(context, '${r['error'] ?? "Couldn't reach the AI. Please try again."}');
    }
  }

  Future<void> _saveNotes() async {
    final body = _notes.text.trim();
    if (body.isEmpty || body == _savedNotes) return;
    final (_, to) = _range;
    final ok = await attempt(context, () async {
      if (_savedNotes == null) {
        await Rows.instance.insert('weekly_reviews', {'week_end': to, 'body': body});
      } else {
        await Rows.instance.update('weekly_reviews', {'week_end': to}, {'body': body});
      }
    }, done: 'Saved');
    if (ok) _savedNotes = body;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (from, to) = _range;
    final atLatest = _yearly ? _end.substring(0, 4) == todayIso().substring(0, 4) : _monthly ? monthStart(_end) == monthStart(todayIso()) : _end == todayIso();
    final title = _yearly ? from.substring(0, 4) : _monthly ? monthLabel(from) : '${_short(from)} – ${_short(to)}';
    return AreaPage(
      title: _yearly ? 'Year in review' : _monthly ? 'Monthly report' : 'Weekly review',
      actions: [
        if (_yearly)
          IconButton(
            tooltip: 'Year Wrapped',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WrappedScreen(year: int.parse(_end.substring(0, 4))))),
          )
        else if (_monthly)
          IconButton(
            tooltip: 'Share this month',
            icon: const Icon(Icons.ios_share),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ShareScreen(month: _end.substring(0, 7)))),
          ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(52),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: 'week', label: Text('Week')), ButtonSegment(value: 'month', label: Text('Month')), ButtonSegment(value: 'year', label: Text('Year'))],
            selected: {_mode},
            onSelectionChanged: (s) {
              if (s.first != 'week' && !requirePro(context, 'report')) return;
              _mode = s.first;
              _end = todayIso();
              _load();
            },
          ),
        ),
      ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(16), child: LoadError(error: _error, onRetry: _load)))
          : _loading || _now == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 60), children: [
                Row(children: [
                  IconButton(onPressed: () => _move(-1), icon: const Icon(Icons.chevron_left)),
                  Expanded(child: Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 16))),
                  IconButton(onPressed: atLatest ? null : () => _move(1), icon: const Icon(Icons.chevron_right)),
                ]),
                const SizedBox(height: 8),
                ..._body(p),
              ]),
            ),
    );
  }

  String _short(String iso) {
    final d = parseIso(iso);
    return '${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
  }

  List<Widget> _body(Palette p) {
    final n = _now!, b = _before!;
    if (n.checkins == 0 && n.habitRate == null && n.spent == 0) {
      return [const EmptyState(emoji: '🗓️', title: 'Not much logged yet', hint: 'Check in, tick habits or log money on a few days and your review fills in here.')];
    }
    final line = digest(n, b);
    String delta(double? a, double? c, {int dp = 1, bool lowerBetter = false}) {
      if (a == null || c == null || (a - c).abs() < 0.05) return '';
      return '${a > c ? '↑' : '↓'} ${dp == 0 ? formatCount((a - c).abs().round()) : (a - c).abs().toStringAsFixed(dp)}';
    }

    Color dc(double? a, double? c, {bool lowerBetter = false}) => a == null || c == null ? p.muted : ((a > c) != lowerBetter ? p.good : p.bad);

    Widget tile(String emoji, String label, String value, String d, Color c) => GlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$emoji  $label', style: TextStyle(color: p.muted, fontSize: 12)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(color: p.text, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
            Text(d.isEmpty ? ' ' : d, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
        );

    final tiles = [
      tile('😊', 'Mood', n.mood?.toStringAsFixed(1) ?? '–', delta(n.mood, b.mood), dc(n.mood, b.mood)),
      tile('✅', 'Habits', n.habitRate == null ? '–' : '${(n.habitRate! * 100).round()}%', n.habitRate == null || b.habitRate == null ? '' : delta(n.habitRate! * 100, b.habitRate! * 100, dp: 0).let((s) => s.isEmpty ? '' : '$s pts'), dc(n.habitRate, b.habitRate)),
      tile('😴', 'Sleep', n.sleepH == null ? '–' : '${n.sleepH!.toStringAsFixed(1)} h', delta(n.sleepH, b.sleepH), dc(n.sleepH, b.sleepH)),
      tile('👟', 'Steps / day', n.steps == null ? '–' : NumberFormatX.compact(n.steps!), delta(n.steps, b.steps, dp: 0), dc(n.steps, b.steps)),
      tile('🧠', 'Deep work', '${n.deepH.toStringAsFixed(1)} h', b.deepH == 0 ? '' : delta(n.deepH, b.deepH), dc(n.deepH, b.deepH)),
      tile('💸', 'Spent', formatMoney(n.spent.round(), _currency), b.spent == 0 ? '' : '${n.spent > b.spent ? '↑' : '↓'} ${formatMoney((n.spent - b.spent).abs().round(), _currency)}', dc(n.spent.toDouble(), b.spent.toDouble(), lowerBetter: true)),
    ];

    final habitName = {for (final h in _habits) h.id: '${h.emoji ?? '•'} ${h.name}'};
    final rates = n.habitRates.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxCat = n.byCategory.values.fold<num>(0, (m, v) => v > m ? v : m);

    return [
      if (line.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(colors: [p.accent.withValues(alpha: 0.16), p.accent2.withValues(alpha: 0.12)]),
            border: Border.all(color: p.accent.withValues(alpha: 0.3)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Your ${_yearly ? 'year' : _monthly ? 'month' : 'week'} in one line', style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(line, style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 4),
            Text('${n.checkins} of ${n.days} days checked in · compared with the ${_yearly ? 'same stretch last year' : _monthly ? 'month before' : 'week before'}', style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
        ),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
      }),
      if (n.best != null) ...[
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardTitle('Best and toughest day'),
            _day(p, '🌟', n.best!),
            if (n.worst != null && n.worst!.date != n.best!.date) _day(p, '🌧️', n.worst!),
          ]),
        ),
      ],
      if (n.wins.isNotEmpty) ...[
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardTitle('🎉 What went well'),
            for (final (d, w) in n.wins.take(_yearly ? 15 : _monthly ? 10 : 7))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 54, child: Text(_short(d), style: TextStyle(color: p.muted, fontSize: 12))),
                  Expanded(child: Text(w, style: TextStyle(color: p.text))),
                ]),
              ),
          ]),
        ),
      ],
      if (rates.isNotEmpty) ...[
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardTitle('Habits'),
            for (final e in rates)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(flex: 5, child: Text(habitName[e.key] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text))),
                  Expanded(flex: 4, child: Bar(e.value, height: 6)),
                  SizedBox(width: 44, child: Text('${(e.value * 100).round()}%', textAlign: TextAlign.right, style: TextStyle(color: p.muted, fontSize: 12))),
                ]),
              ),
          ]),
        ),
      ],
      if (n.byCategory.isNotEmpty) ...[
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardTitle('Where the money went', trailing: Text(n.earned > 0 ? 'In ${formatMoney(n.earned.round(), _currency)}' : '', style: TextStyle(color: p.good, fontSize: 12))),
            for (final e in n.byCategory.entries.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(flex: 4, child: Text(e.key, style: TextStyle(color: p.text))),
                  Expanded(flex: 4, child: Bar(maxCat == 0 ? 0 : e.value / maxCat, height: 6, color: p.accent2)),
                  SizedBox(width: 84, child: Text(formatMoney(e.value.round(), _currency), textAlign: TextAlign.right, style: TextStyle(color: p.muted, fontSize: 12))),
                ]),
              ),
          ]),
        ),
      ],
      if (_monthly && !_yearly) ...[const SizedBox(height: 12), MonthExtrasCards(key: ValueKey(_range.$1), start: _range.$1, end: _range.$2)],
      if (!_monthly) ...[
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardTitle(
              'Your week, in words',
              trailing: Pro.ai ? TextButton.icon(onPressed: _writing ? null : _writeAi, icon: const Icon(Icons.auto_awesome, size: 16), label: Text(_writing ? 'Writing…' : (_savedNotes == null ? 'Write with AI' : 'Rewrite'))) : null,
            ),
            TextField(
              controller: _notes,
              minLines: 3,
              maxLines: 8,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'What worked? What will you change next week?'),
            ),
            Row(children: [
              Expanded(child: Text(Pro.ai ? 'Write your own, or let the AI write it from your numbers. Your journal isn\'t shared.' : 'What worked, and what will you change?', style: TextStyle(color: p.muted, fontSize: 12))),
              const SizedBox(width: 8),
              FilledButton.tonal(onPressed: _saveNotes, child: const Text('Save')),
            ]),
          ]),
        ),
      ],
    ];
  }

  Widget _day(Palette p, String emoji, DailyEntry e) {
    const faces = ['😞', '🙁', '😐', '🙂', '😄'];
    final m = e.rating('mood')!;
    final note = e.text('went_well') ?? e.text('note') ?? e.text('could_improve');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(emoji, style: const TextStyle(fontSize: 20)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${longDate(e.date)}  ${faces[(m - 1).clamp(0, 4)]}', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
            if (note != null) Text(note, style: TextStyle(color: p.muted, fontSize: 13)),
          ]),
        ),
      ]),
    );
  }
}

DateTime _local(String iso) {
  final d = parseIso(iso);
  return DateTime(d.year, d.month, d.day);
}

class NumberFormatX {
  static String compact(double v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.round().toString();
}

extension _Let on String {
  String let(String Function(String) f) => f(this);
}
