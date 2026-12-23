import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart';
import '../fitness/fitness_screen.dart';

/// The evening check-in: one record per day in daily_entries, the same
/// fields as the web form. Saving again updates the same record.
class CheckinScreen extends StatefulWidget {
  const CheckinScreen({super.key, required this.date});
  final String date;

  @override
  State<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends State<CheckinScreen> {
  DailyEntry? _entry;
  final _ratings = <String, int?>{};
  TimeOfDay? _bed, _wake;
  final _text = {for (final k in ['went_well', 'grateful_for', 'could_improve', 'note', 'top_focus']) k: TextEditingController()};
  final _water = TextEditingController();
  final _steps = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Api.instance.entry(widget.date).then((e) {
      if (!mounted) return;
      setState(() {
        _entry = e;
        for (final k in ['mood', 'energy', 'stress', 'sleep_quality']) {
          _ratings[k] = e.rating(k);
        }
        _bed = _parseTime(e.text('bedtime'));
        _wake = _parseTime(e.text('wake_time'));
        _text.forEach((k, c) => c.text = e.text(k) ?? '');
        _water.text = e.waterMl?.toString() ?? '';
        _steps.text = e.steps?.toString() ?? '';
      });
    }).catchError((Object e) {
      if (mounted) toast(context, friendlyError(e));
    });
  }

  static TimeOfDay? _parseTime(String? s) => s == null || s.length < 5 ? null : TimeOfDay(hour: int.parse(s.substring(0, 2)), minute: int.parse(s.substring(3, 5)));
  static String? _time(TimeOfDay? t) => t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  static String? _orNull(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _save() async {
    final water = int.tryParse(_water.text.trim());
    final steps = int.tryParse(_steps.text.trim());
    if (water != null && (water < 0 || water > 20000)) return toast(context, 'Water should be 0 to 20,000 ml');
    if (steps != null && (steps < 0 || steps > 200000)) return toast(context, 'Steps should be 0 to 200,000');
    setState(() => _busy = true);
    try {
      await Api.instance.saveEntry(widget.date, {
        ..._ratings,
        'bedtime': _time(_bed),
        'wake_time': _time(_wake),
        'water_ml': water,
        'steps': steps,
        for (final e in _text.entries) e.key: _orNull(e.value.text),
      });
      if (mounted) {
        toast(context, 'Check-in saved');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final isToday = widget.date == todayIso();
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: Text(isToday ? 'Evening check-in' : longDate(widget.date))),
      body: Aurora(
        child: _entry == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                if (widget.date.compareTo(todayIso()) < 0) WorkoutDay(date: widget.date),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('How was today?'),
                    RatingRow(label: 'Mood', value: _ratings['mood'], faces: const ['😞', '🙁', '😐', '🙂', '😄'], onChanged: (v) => setState(() => _ratings['mood'] = v)),
                    RatingRow(label: 'Energy', value: _ratings['energy'], faces: const ['🪫', '😴', '😐', '⚡', '🚀'], onChanged: (v) => setState(() => _ratings['energy'] = v)),
                    RatingRow(label: 'Stress', value: _ratings['stress'], faces: const ['😌', '🙂', '😐', '😬', '🤯'], onChanged: (v) => setState(() => _ratings['stress'] = v)),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('Sleep'),
                    Row(children: [
                      Expanded(child: _TimeField(label: 'Went to bed', value: _bed, onChanged: (t) => setState(() => _bed = t))),
                      const SizedBox(width: 10),
                      Expanded(child: _TimeField(label: 'Woke up', value: _wake, onChanged: (t) => setState(() => _wake = t))),
                    ]),
                    const SizedBox(height: 10),
                    RatingRow(label: 'Sleep quality', value: _ratings['sleep_quality'], faces: const ['1', '2', '3', '4', '5'], onChanged: (v) => setState(() => _ratings['sleep_quality'] = v)),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('Body'),
                    Row(children: [
                      Expanded(child: TextField(controller: _water, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Water (ml)'))),
                      const SizedBox(width: 10),
                      Expanded(child: TextField(controller: _steps, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Steps'))),
                    ]),
                  ]),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const CardTitle('Journal'),
                    _Area(c: _text['went_well']!, label: '🏆 Wins today, big or small'),
                    _Area(c: _text['grateful_for']!, label: '🙏 Grateful for'),
                    _Area(c: _text['could_improve']!, label: "🔁 What I'd do differently"),
                    _Area(c: _text['note']!, label: '📝 Anything else on your mind?'),
                    TextField(controller: _text['top_focus'], maxLength: 200, decoration: const InputDecoration(labelText: 'Focus for tomorrow', counterText: '')),
                  ]),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save check-in')),
                const SizedBox(height: 8),
                Text('Only you can see this.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
      ),
    );
  }
}

class RatingRow extends StatelessWidget {
  const RatingRow({super.key, required this.label, required this.value, required this.faces, required this.onChanged});
  final String label;
  final int? value;
  final List<String> faces;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        SizedBox(width: 96, child: Text(label, style: TextStyle(color: p.text, fontWeight: FontWeight.w500))),
        for (var i = 1; i <= 5; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(value == i ? null : i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 40,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: value == i ? p.accentSoft : p.surface2.withValues(alpha: 0.6),
                  border: Border.all(color: value == i ? p.accent : Colors.transparent, width: 1.5),
                ),
                child: Text(faces[i - 1], style: TextStyle(fontSize: 18, color: p.text, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
      ]),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField({required this.label, required this.value, required this.onChanged});
  final String label;
  final TimeOfDay? value;
  final ValueChanged<TimeOfDay?> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () async {
          final t = await showTimePicker(context: context, initialTime: value ?? const TimeOfDay(hour: 23, minute: 0));
          if (t != null) onChanged(t);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.schedule, size: 18)),
          child: Text(value?.format(context) ?? '—'),
        ),
      );
}

class _Area extends StatelessWidget {
  const _Area({required this.c, required this.label});
  final TextEditingController c;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(controller: c, minLines: 2, maxLines: 5, maxLength: 4000, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: label, alignLabelWithHint: true, counterText: '')),
      );
}
