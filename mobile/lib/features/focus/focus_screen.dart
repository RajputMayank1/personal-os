import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bar_chart.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';

/// 25, 50 or 90-minute focus sessions or an open timer, saved to time_entries
/// like the web app (one running at a time, shared across devices).
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key});
  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  TimeEntry? _running;
  List<TimeEntry> _recent = [];
  Goals _goals = const Goals();
  final _label = TextEditingController(text: 'Deep work');
  bool _deep = true;
  bool _loaded = false;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final r = _running;
      if (r == null) return;
      if (r.plannedMin != null && AppClock.now().difference(r.startedAt).inSeconds >= r.plannedMin! * 60) {
        _stop(finished: true);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Object? _error;
  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final now = DateTime.now();
      final r = await Future.wait([Api.instance.runningTimer(), Api.instance.timeEntries(DateTime(now.year, now.month, now.day - 6)), Api.instance.goals()]);
      if (!mounted) return;
      setState(() {
        _running = r[0] as TimeEntry?;
        _recent = (r[1] as List<TimeEntry>).where((e) => e.endedAt != null).toList();
        _goals = r[2] as Goals;
        _loaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      if (!_loaded) return setState(() => _error = e);
      toast(context, "Couldn't refresh. Pull down to try again.");
    }
  }

  Future<void> _start(int? minutes) async {
    final label = _label.text.trim().isEmpty ? 'Focus' : _label.text.trim();
    try {
      final e = await Api.instance.startTimer(label: label.length > 60 ? label.substring(0, 60) : label, deep: _deep, plannedMin: minutes);
      HapticFeedback.mediumImpact();
      setState(() => _running = e);
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
      _load();
    }
  }

  Future<void> _stop({bool finished = false}) async {
    final r = _running;
    if (r == null) return;
    setState(() => _running = null);
    try {
      await Api.instance.stopTimer(r.id);
      HapticFeedback.heavyImpact();
      if (mounted) toast(context, finished ? 'Session complete: ${r.plannedMin} min of ${r.label}' : 'Saved ${r.minutes} min');
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    final dates = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
    int deepOn(String d) => _recent.where((e) => e.deep && isoDate(e.startedAt) == d).fold(0, (s, e) => s + e.minutes);
    final todayMin = deepOn(today);
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Focus')),
      body: Aurora(
        child: !_loaded
            ? (_error == null ? const Center(child: CircularProgressIndicator()) : Center(child: Padding(padding: const EdgeInsets.all(16), child: LoadError(error: _error, onRetry: _load))))
            : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: _running != null ? _runningView(p, _running!) : _startView(p),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CardTitle('Deep work', trailing: Text('${_fmt(todayMin)} of ${_fmt(_goals.deepWorkMin)} today', style: TextStyle(color: p.muted, fontSize: 12))),
                    BarChart(
                      values: [for (final d in dates) deepOn(d)],
                      goal: _goals.deepWorkMin > 0 ? _goals.deepWorkMin : null,
                      labels: [for (final d in dates) weekdayShort[weekdayBit(d)].substring(0, 1)],
                      color: p.accent2,
                      format: (n) => _fmt(n.round()),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                if (_recent.isNotEmpty)
                  GlassCard(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const CardTitle('This week'),
                      for (final e in _recent.take(12))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(children: [
                            Text(e.deep ? '🧠' : '⏱️', style: const TextStyle(fontSize: 18)),
                            const SizedBox(width: 10),
                            Expanded(child: Text(e.label, style: TextStyle(color: p.text))),
                            Text('${weekdayShort[weekdayBit(isoDate(e.startedAt))]} · ${_fmt(e.minutes)}', style: TextStyle(color: p.muted, fontSize: 12)),
                          ]),
                        ),
                    ]),
                  ),
              ]),
      ),
    );
  }

  Widget _startView(Palette p) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: _label, maxLength: 60, decoration: const InputDecoration(labelText: 'What are you focusing on?', counterText: '')),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Deep work'), subtitle: const Text('Counts toward your daily goal'), value: _deep, onChanged: (v) => setState(() => _deep = v)),
        const SizedBox(height: 4),
        Row(children: [
          for (final m in [25, 50, 90]) ...[
            Expanded(child: FilledButton(style: FilledButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => _start(m), child: Text('$m min'))),
            const SizedBox(width: 8),
          ],
          Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => _start(null), child: const Text('Timer'))),
        ]),
      ]);

  Widget _runningView(Palette p, TimeEntry r) {
    final secs = AppClock.now().difference(r.startedAt).inSeconds;
    final planned = r.plannedMin == null ? null : r.plannedMin! * 60;
    final shown = planned == null ? secs : (planned - secs).clamp(0, planned);
    final mm = (shown ~/ 60).toString().padLeft(2, '0'), ss = (shown % 60).toString().padLeft(2, '0');
    return Column(children: [
      Text(r.label, style: TextStyle(color: p.muted)),
      const SizedBox(height: 16),
      SizedBox(
        width: 200,
        height: 200,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: planned == null ? null : secs / planned,
              strokeWidth: 10,
              strokeCap: StrokeCap.round,
              backgroundColor: p.surface2,
              color: p.accent,
            ),
          ),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text(secs >= 3600 && planned == null ? '${secs ~/ 3600}:${((secs % 3600) ~/ 60).toString().padLeft(2, '0')}:$ss' : '$mm:$ss',
                style: TextStyle(fontSize: 44, fontWeight: FontWeight.w700, color: p.text, fontFeatures: const [FontFeature.tabularFigures()])),
            Text(planned == null ? 'elapsed' : 'left of ${r.plannedMin} min', style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
        ]),
      ),
      const SizedBox(height: 20),
      FilledButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_rounded), label: const Text('Stop and save')),
    ]);
  }
}

String _fmt(int min) => min >= 60 ? '${min ~/ 60}h ${min % 60}m' : '${min}m';
