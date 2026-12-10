import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import '../patterns/patterns.dart';
import '../patterns/patterns_data.dart';
import '../pro/pro_gate.dart';
import 'experiments_calc.dart';

const _metricHint = {'sleep': 'that night', 'sleep_quality': 'that night', 'spend': 'per day'};

/// Shared data for the list and the detail pages.
class _Data {
  List<Experiment> experiments = [];
  Map<String, Map<String, bool>> logs = {};
  DayRows rows = {};
  String currency = 'INR';
  String money(num n) => formatMoney(n.round(), currency);

  Future<void> load(String today, {String? id}) async {
    final r = await Future.wait<Object>([
      Rows.instance.list('experiments', eq: {'id': ?id}, order: 'start_date', ascending: false, limit: 50),
      Api.instance.profile(),
    ]);
    experiments = [for (final x in r[0] as List<Map<String, dynamic>>) Experiment.fromRow(x)];
    currency = (r[1] as Profile).currency;
    logs = {};
    if (experiments.isEmpty) {
      rows = {};
      return;
    }
    final from = (experiments.map((e) => experimentDates(e).baseStart).toList()..sort()).first;
    final ends = experiments.map((e) => experimentDates(e).end).toList()..sort();
    final last = ends.last.compareTo(today) < 0 ? ends.last : today;
    final res = await Future.wait<Object>([
      Rows.instance.list('experiment_logs', gteColumn: 'log_date', gteValue: experiments.map((e) => e.startDate).reduce((a, b) => a.compareTo(b) < 0 ? a : b)),
      loadRows(from, last),
    ]);
    final ids = {for (final e in experiments) e.id};
    for (final l in res[0] as List<Map<String, dynamic>>) {
      final eid = '${l['experiment_id']}';
      if (ids.contains(eid)) (logs[eid] ??= {})['${l['log_date']}'] = l['kept'] == true;
    }
    rows = (res[1] as ({DayRows rows, int checkins})).rows;
  }

  Future<void> setLog(String id, String date, bool? kept) async {
    if (kept == null) {
      await Rows.instance.delete('experiment_logs', {'experiment_id': id, 'log_date': date});
      logs[id]?.remove(date);
    } else {
      final existing = logs[id]?.containsKey(date) ?? false;
      if (existing) {
        await Rows.instance.update('experiment_logs', {'experiment_id': id, 'log_date': date}, {'kept': kept});
      } else {
        await Rows.instance.insert('experiment_logs', {'experiment_id': id, 'log_date': date, 'kept': kept});
      }
      (logs[id] ??= {})[date] = kept;
    }
  }
}

/// Try one change for a couple of weeks and see what it really does.
class ExperimentsScreen extends StatefulWidget {
  const ExperimentsScreen({super.key, this.suggestion});

  /// A test suggested by a pattern: title, change and the metric it moved.
  final ({String title, String change, String metric})? suggestion;

  @override
  State<ExperimentsScreen> createState() => _ExperimentsScreenState();
}

class _ExperimentsScreenState extends State<ExperimentsScreen> with Loader {
  final _d = _Data();
  final _today = todayIso();
  bool _offered = false;

  @override
  Future<void> fetch() async {
    await _d.load(_today);
    if (!_offered && widget.suggestion != null && mounted) {
      _offered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _new(initial: widget.suggestion));
    }
  }

  Future<void> _new({({String title, String change, String metric})? initial}) async {
    final live = _d.experiments.where((e) => isLive(e, _today)).length;
    if (live >= maxActiveExperiments) {
      toast(context, 'You can run up to $maxActiveExperiments experiments at once. End one first.');
      return;
    }
    final ok = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => _NewExperimentSheet(today: _today, initial: initial));
    if (ok == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final live = _d.experiments.where((e) => isLive(e, _today)).toList();
    final past = _d.experiments.where((e) => !isLive(e, _today)).toList();
    return AreaPage(
      title: 'Experiments',
      fab: loading || live.length >= maxActiveExperiments ? null : AddFab(onPressed: () => _new(), label: 'New experiment'),
      body: ProGate(
        feature: 'experiments',
        detail: 'Try one change for 7 to 30 days and see whether your mood, sleep or spending really changed.',
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                  Text('Try one change for a couple of weeks and see what it really does.', style: TextStyle(color: p.muted, fontSize: 13)),
                  const SizedBox(height: 12),
                  if (live.isNotEmpty) ...[
                    GlassCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const CardTitle('Running now'),
                        for (final (i, e) in live.indexed) ...[
                          if (i > 0) Divider(color: p.border, height: 24),
                          _LiveExperiment(e: e, data: _d, today: _today, onOpen: () => _open(e), onChanged: () => setState(() {})),
                        ],
                      ]),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (live.length >= maxActiveExperiments)
                    GlassCard(child: Text("You're running $maxActiveExperiments already. Finish or end one to start another; fewer at once makes each result clearer.", style: TextStyle(color: p.muted, fontSize: 13)))
                  else
                    _Ideas(onPick: (t) => _new(initial: (title: t.title, change: t.change, metric: ''))),
                  if (past.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    GlassCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const CardTitle('Finished'),
                        for (final e in past) _PastRow(e: e, r: experimentResult(e, _d.logs[e.id] ?? const {}, _d.rows, _today, _d.money), onTap: () => _open(e)),
                      ]),
                    ),
                  ],
                  if (_d.experiments.isEmpty) ...[
                    const SizedBox(height: 12),
                    const EmptyState(emoji: '🧪', title: 'No experiments yet', hint: 'Pick an idea above or start your own. Keep checking in as usual; that is where the numbers come from.'),
                  ],
                ]),
              ),
      ),
    );
  }

  Future<void> _open(Experiment e) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExperimentDetailScreen(id: e.id)));
    reload();
  }
}

class _Ideas extends StatelessWidget {
  const _Ideas({required this.onPick});
  final void Function(({String title, String change, int days, List<String> metrics})) onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('Ideas to try'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in experimentTemplates)
            ActionChip(
              avatar: Text(_emojiFor(t.metrics.first)),
              label: Text(t.title),
              backgroundColor: p.surface2.withValues(alpha: 0.6),
              side: BorderSide(color: p.border),
              onPressed: () => onPick(t),
            ),
        ]),
      ]),
    );
  }
}

String _emojiFor(String metric) => switch (metric) {
      'sleep' || 'sleep_quality' => '😴',
      'mood' => '😊',
      'energy' => '⚡',
      'stress' => '🧘',
      'steps' => '👟',
      'spend' => '💸',
      _ => '🧪',
    };

/// Yes / no for one day. Tapping the chosen answer again clears it.
class _DayAnswer extends StatelessWidget {
  const _DayAnswer({required this.label, required this.value, required this.onSet});
  final String label;
  final bool? value;
  final ValueChanged<bool?> onSet;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget btn(bool on, bool good, IconData icon, String text) {
      final c = good ? p.good : p.bad;
      return Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(
          color: on ? c : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: on ? c : p.border)),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              HapticFeedback.selectionClick();
              onSet(on ? null : good);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: on ? Colors.white : p.text),
                const SizedBox(width: 4),
                Text(text, style: TextStyle(color: on ? Colors.white : p.text, fontSize: 13, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      );
    }

    return Row(children: [
      Expanded(child: Text(label, style: TextStyle(color: p.text, fontSize: 13))),
      btn(value == true, true, Icons.check, 'Kept to it'),
      btn(value == false, false, Icons.close, "Didn't"),
    ]);
  }
}

class _LiveExperiment extends StatelessWidget {
  const _LiveExperiment({required this.e, required this.data, required this.today, required this.onOpen, required this.onChanged});
  final Experiment e;
  final _Data data;
  final String today;
  final VoidCallback onOpen, onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = experimentDates(e);
    final logs = data.logs[e.id] ?? const <String, bool>{};
    final started = today.compareTo(d.start) >= 0;
    final yesterday = addDays(today, -1);
    final day = dayNumber(e, today);
    Future<void> set(String date, bool? kept) async {
      if (await attempt(context, () => data.setLog(e.id, date, kept))) onChanged();
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        onTap: onOpen,
        child: Row(children: [
          SizedBox(
            width: 40,
            height: 40,
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: started ? day / e.days : 0, strokeWidth: 3.5, backgroundColor: p.border, color: p.accent),
              Text(started ? '$day' : '–', style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              Text(started ? 'Day $day of ${e.days}' : 'Starts ${shortDate(d.start)}', style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
          Icon(Icons.chevron_right, color: p.muted),
        ]),
      ),
      if (e.change != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(e.change!, style: TextStyle(color: p.muted, fontSize: 12))),
      if (started && today.compareTo(d.end) <= 0) ...[const SizedBox(height: 8), _DayAnswer(label: 'Today?', value: logs[today], onSet: (k) => set(today, k))],
      if (yesterday.compareTo(d.start) >= 0 && yesterday.compareTo(d.end) <= 0 && logs[yesterday] == null) ...[
        const SizedBox(height: 6),
        _DayAnswer(label: 'Yesterday?', value: logs[yesterday], onSet: (k) => set(yesterday, k)),
      ],
    ]);
  }
}

const verdictLabel = {'better': 'Better', 'worse': 'Worse', 'same': 'No clear change', 'early': 'Too early'};

class VerdictBadge extends StatelessWidget {
  const VerdictBadge(this.v, {super.key});
  final String v;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Pill(verdictLabel[v]!, color: v == 'better' ? p.good : v == 'worse' ? p.bad : p.muted);
  }
}

class _PastRow extends StatelessWidget {
  const _PastRow({required this.e, required this.r, required this.onTap});
  final Experiment e;
  final ExperimentResult r;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = experimentDates(e);
    final shown = r.results.where((x) => x.verdict == 'better' || x.verdict == 'worse').toList();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(e.title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
            Text('${shortDate(d.start)} – ${shortDate(d.end)}${r.state == 'stopped' ? ' · ended early' : ''}', style: TextStyle(color: p.muted, fontSize: 11)),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final x in (shown.isNotEmpty ? shown : r.results.take(1)))
              Row(mainAxisSize: MainAxisSize.min, children: [VerdictBadge(x.verdict), const SizedBox(width: 4), Text(metricInfo(x.metric).label, style: TextStyle(color: p.muted, fontSize: 12))]),
          ]),
        ]),
      ),
    );
  }
}

class _NewExperimentSheet extends StatefulWidget {
  const _NewExperimentSheet({required this.today, this.initial});
  final String today;
  final ({String title, String change, String metric})? initial;
  @override
  State<_NewExperimentSheet> createState() => _NewExperimentSheetState();
}

class _NewExperimentSheetState extends State<_NewExperimentSheet> {
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _change = TextEditingController(text: widget.initial?.change ?? '');
  late Set<String> _metrics;
  int _days = 14;
  bool _tomorrow = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = experimentTemplates.where((t) => t.title == widget.initial?.title).firstOrNull;
    _metrics = t != null ? {...t.metrics} : {if (widget.initial?.metric.isNotEmpty ?? false) widget.initial!.metric};
    if (t != null) _days = t.days;
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return toast(context, 'Give it a name');
    if (_metrics.isEmpty) return toast(context, 'Pick at least one thing to measure');
    setState(() => _saving = true);
    final ok = await attempt(context, () async {
      final current = await Rows.instance.list('experiments', eq: {'stopped_on': null}, gteColumn: 'start_date', gteValue: addDays(widget.today, -60));
      if (current.map(Experiment.fromRow).where((e) => isLive(e, widget.today)).length >= maxActiveExperiments) {
        throw const ApiError('You can run up to $maxActiveExperiments experiments at once. End one first.');
      }
      await Rows.instance.insert('experiments', {
        'title': title.substring(0, math.min(80, title.length)),
        'change': _change.text.trim().isEmpty ? null : _change.text.trim(),
        'days': _days,
        'baseline_days': math.max(14, _days),
        'metrics': [for (final m in metrics) if (_metrics.contains(m.id)) m.id],
        'start_date': _tomorrow ? addDays(widget.today, 1) : widget.today,
      });
    }, done: 'Started “$title”');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget label(String s) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(s, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)));
    ChoiceChip chip(String text, bool on, VoidCallback tap) => ChoiceChip(label: Text(text), selected: on, onSelected: (_) => tap(), showCheckmark: false);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('New experiment', style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'What are you trying?', hintText: 'e.g. No caffeine after noon')),
            TextField(controller: _change, maxLength: 200, decoration: const InputDecoration(labelText: 'The rule, so you know if you kept to it (optional)', hintText: 'e.g. No coffee or tea after 12pm')),
            label('What should it change? Pick up to 4'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final m in metrics)
                FilterChip(
                  label: Text(_metricHint[m.id] == null ? m.label : '${m.label} · ${_metricHint[m.id]}'),
                  selected: _metrics.contains(m.id),
                  onSelected: (on) => setState(() {
                    if (!on) {
                      _metrics.remove(m.id);
                    } else if (_metrics.length < 4) {
                      _metrics.add(m.id);
                    }
                  }),
                ),
            ]),
            label('For how long?'),
            Wrap(spacing: 6, children: [for (final n in const [7, 14, 21, 30]) chip('$n days', _days == n, () => setState(() => _days = n))]),
            label('Starting'),
            Wrap(spacing: 6, children: [chip('Today', !_tomorrow, () => setState(() => _tomorrow = false)), chip('Tomorrow', _tomorrow, () => setState(() => _tomorrow = true))]),
            const SizedBox(height: 12),
            Text(
              'Each day, tick whether you kept to it. At the end, the days you kept to it are compared with the ${math.max(14, _days)} days before you started. Keep checking in as usual; that is where the numbers come from.',
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _saving || _metrics.isEmpty ? null : _save, child: Text(_saving ? 'Starting…' : 'Start experiment')),
            ),
          ]),
        ),
      ),
    );
  }
}

/// One experiment: progress, results and each day.
class ExperimentDetailScreen extends StatefulWidget {
  const ExperimentDetailScreen({super.key, required this.id});
  final String id;
  @override
  State<ExperimentDetailScreen> createState() => _ExperimentDetailScreenState();
}

class _ExperimentDetailScreenState extends State<ExperimentDetailScreen> with Loader {
  final _d = _Data();
  final _today = todayIso();

  @override
  Future<void> fetch() => _d.load(_today, id: widget.id);

  Future<void> _stop(Experiment e) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('End this experiment?'),
        content: const Text('Your results so far are kept.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep going')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('End it'))],
      ),
    );
    if (yes != true || !mounted) return;
    final stoppedOn = _today.compareTo(e.startDate) < 0 ? addDays(e.startDate, -1) : _today;
    if (await attempt(context, () => Rows.instance.update('experiments', {'id': e.id}, {'stopped_on': stoppedOn}), done: 'Ended. Your results so far are kept.')) reload();
  }

  Future<void> _delete(Experiment e) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete “${e.title}”?'),
        content: const Text('This removes the experiment and its daily ticks.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))],
      ),
    );
    if (yes != true || !mounted) return;
    if (await attempt(context, () => Rows.instance.delete('experiments', {'id': e.id}), done: 'Experiment deleted') && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final e = _d.experiments.firstOrNull;
    if (loading || e == null) {
      return AreaPage(title: 'Experiment', body: Center(child: loading ? const CircularProgressIndicator() : Text('Experiment not found', style: TextStyle(color: p.muted))));
    }
    final logs = _d.logs[e.id] ?? const <String, bool>{};
    final r = experimentResult(e, logs, _d.rows, _today, _d.money);
    final d = experimentDates(e);
    final live = r.state == 'running' || r.state == 'upcoming';
    final status = switch (r.state) {
      'upcoming' => 'Starts ${shortDate(d.start)}',
      'running' => 'Day ${r.day} of ${e.days} · ends ${shortDate(d.plannedEnd)}',
      'stopped' => 'Ended early on ${shortDate(d.end)}',
      _ => 'Finished ${shortDate(d.end)}',
    };
    Future<void> set(String date, bool? kept) async {
      if (await attempt(context, () => _d.setLog(e.id, date, kept))) setState(() {});
    }

    return AreaPage(
      title: e.title,
      actions: [
        PopupMenuButton<String>(
          onSelected: (v) => v == 'stop' ? _stop(e) : _delete(e),
          itemBuilder: (_) => [if (live) const PopupMenuItem(value: 'stop', child: Text('End early')), const PopupMenuItem(value: 'delete', child: Text('Delete'))],
        ),
      ],
      body: RefreshIndicator(
        onRefresh: reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
          Text(status, style: TextStyle(color: p.accent, fontWeight: FontWeight.w600)),
          if (e.change != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('The rule: ${e.change}', style: TextStyle(color: p.muted, fontSize: 13))),
          const SizedBox(height: 12),
          GlassCard(
            child: Row(children: [
              Expanded(child: Stat(label: 'Kept to it', value: '${r.kept}', color: p.good)),
              Expanded(child: Stat(label: "Didn't", value: '${r.missed}', color: r.missed > 0 ? p.bad : null)),
              Expanded(child: Stat(label: 'Not ticked', value: '${r.unlogged}')),
            ]),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardTitle(live ? 'Results so far' : 'Results'),
              for (final x in r.results)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    VerdictBadge(x.verdict),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.text, style: TextStyle(color: p.text, fontSize: 14)),
                        const SizedBox(height: 2),
                        Text(x.detail, style: TextStyle(color: p.muted, fontSize: 12)),
                      ]),
                    ),
                  ]),
                ),
              const SizedBox(height: 6),
              Text(
                'Compares the days you kept to it with ${shortDate(d.baseStart)} – ${shortDate(d.baseEnd)}, the ${e.baselineDays} days before you started. Days you didn\'t keep to it are left out. Other things in life change too, so read this as a strong hint rather than proof; running it again later is the best check.',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ]),
          ),
          if (r.state != 'upcoming') ...[
            const SizedBox(height: 12),
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardTitle('Each day'),
                if (_today.compareTo(d.start) >= 0 && _today.compareTo(d.end) <= 0) ...[_DayAnswer(label: 'Today?', value: logs[_today], onSet: (k) => set(_today, k)), const SizedBox(height: 12)],
                Text('Tap a day to change it.', style: TextStyle(color: p.muted, fontSize: 12)),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 7,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  children: [
                    for (final (i, day) in dateRange(d.start, d.end).indexed) _DayCell(n: i + 1, value: logs[day], future: day.compareTo(_today) > 0, today: day == _today, onTap: () => set(day, logs[day] == true ? false : logs[day] == false ? null : true)),
                  ],
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.n, required this.value, required this.future, required this.today, required this.onTap});
  final int n;
  final bool? value;
  final bool future, today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = value == true ? p.good : value == false ? p.bad : p.border;
    return Opacity(
      opacity: future ? 0.45 : 1,
      child: InkWell(
        onTap: future ? null : onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            color: value == null ? Colors.transparent : c.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: today ? p.accent : c, width: today ? 2 : 1),
          ),
          alignment: Alignment.center,
          child: value == true
              ? Icon(Icons.check, size: 16, color: p.good)
              : value == false
                  ? Icon(Icons.close, size: 16, color: p.bad)
                  : Text('$n', style: TextStyle(color: p.muted, fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      ),
    );
  }
}
