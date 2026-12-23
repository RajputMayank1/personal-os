import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/reminders.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'media.dart';
import 'memories_calc.dart';
import 'memories_data.dart';
import 'private_store.dart';

const _faces = ['😞', '🙁', '😐', '🙂', '😄'];

/// Take today's morning or night selfie, then tag mood and energy. Returns true when saved.
Future<bool> takeSelfie(BuildContext context, {String? slot}) async {
  final t = todayIso();
  final s = slot ?? slotForHour(DateTime.now().hour);
  final rel = await pickPhoto(context, 'selfies', selfie: true, cameraOnly: true);
  if (rel == null || !context.mounted) return false;
  final tags = await showModalBottomSheet<(int?, int?)>(context: context, showDragHandle: true, builder: (_) => const _TagSheet());
  await Memories.putSelfie(Selfie(date: t, slot: s, file: rel, mood: tags?.$1, energy: tags?.$2, takenAt: DateTime.now().toIso8601String()));
  return true;
}

class _TagSheet extends StatefulWidget {
  const _TagSheet();
  @override
  State<_TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends State<_TagSheet> {
  int? _mood, _energy;

  Widget _row(String label, int? value, List<String> marks, void Function(int) set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: context.pal.muted, fontSize: 13)),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 1; i <= 5; i++)
            ChoiceChip(label: Text(marks[i - 1], style: const TextStyle(fontSize: 18)), selected: value == i, onSelected: (_) => setState(() => set(i))),
        ]),
      ]);

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('How are you right now?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: context.pal.text)),
            const SizedBox(height: 12),
            _row('Mood', _mood, _faces, (v) => _mood = v),
            const SizedBox(height: 12),
            _row('Energy', _energy, const ['1', '2', '3', '4', '5'], (v) => _energy = v),
            const SizedBox(height: 16),
            Row(children: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Skip')),
              const Spacer(),
              FilledButton(onPressed: () => Navigator.pop(context, (_mood, _energy)), child: const Text('Save')),
            ]),
          ]),
        ),
      );
}

/// A morning and a night selfie each day, tagged with mood and energy, with
/// Day 1 vs today and a timelapse. Photos stay on this phone.
class SelfieScreen extends StatefulWidget {
  const SelfieScreen({super.key});
  @override
  State<SelfieScreen> createState() => _SelfieScreenState();
}

class _SelfieScreenState extends State<SelfieScreen> {
  List<Selfie> _all = [];
  MemorySettings? _s;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final List<Object> r;
    try {
      r = await Future.wait([Memories.selfies(), MemorySettings.load(), PrivateStore.root()]);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _all = timelapseFrames(r[0] as List<Selfie>);
      _s = r[1] as MemorySettings;
      _loading = false;
    });
  }

  Future<void> _take(String slot) async {
    if (await takeSelfie(context, slot: slot)) _load();
  }

  Selfie? _get(String date, String slot) => _all.where((s) => s.date == date && s.slot == slot).firstOrNull;

  void _view(Selfie s) => showDialog(
        context: context,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AspectRatio(aspectRatio: 3 / 4, child: PrivateImage(s.file)),
            ListTile(
              title: Text('${s.slot == 'morning' ? '☀️ Morning' : '🌙 Night'} · ${shortDate(s.date)}'),
              subtitle: Text([if (s.mood != null) 'Mood ${_faces[s.mood! - 1]}', if (s.energy != null) 'Energy ${s.energy}/5'].join(' · ')),
              trailing: IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  _all.remove(s);
                  await PrivateStore.remove(s.file);
                  await Memories.saveSelfies(_all);
                  if (context.mounted) Navigator.pop(context);
                  _load();
                },
              ),
            ),
          ]),
        ),
      );

  Future<void> _pickTime(String current, void Function(String) set) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(current.substring(0, 2)), minute: int.parse(current.substring(3, 5))));
    if (t == null) return;
    set('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    await _s!.save();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = todayIso();
    final streak = selfieStreak(_all, t);
    final days = {for (final s in _all) s.date}.toList()..sort((a, b) => b.compareTo(a));
    return AreaPage(
      title: 'Selfie journal',
      body: _loading
          ? (_failed
              ? ListView(padding: const EdgeInsets.all(16), children: const [
                  EmptyState(emoji: '🤳', title: 'Selfies live on your phone', hint: "This device can't store them. Open SelfStacker on your phone to start."),
                ])
              : const Center(child: CircularProgressIndicator()))
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              Text(
                streak > 0 ? '$streak-day streak · ${_all.length} selfies. They stay on this phone, behind your PIN.' : 'One photo when you wake up and one before bed. They stay on this phone, behind your PIN.',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _slot(p, t, 'morning')),
                const SizedBox(width: 10),
                Expanded(child: _slot(p, t, 'night')),
              ]),
              const SizedBox(height: 12),
              if (_all.length >= 2)
                Row(children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CompareScreen(all: _all))),
                      icon: const Icon(Icons.compare_outlined),
                      label: const Text('Day 1 vs today'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TimelapseScreen(all: _all))),
                      icon: const Icon(Icons.movie_filter_outlined),
                      label: const Text('Timelapse'),
                    ),
                  ),
                ]),
              const SizedBox(height: 16),
              if (days.isNotEmpty) ...[
                const CardTitle('Every day'),
                for (final d in days.take(60))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      SizedBox(width: 92, child: Text(shortDate(d), style: TextStyle(color: p.muted, fontSize: 12))),
                      for (final slot in ['morning', 'night']) ...[
                        Expanded(child: _thumb(p, _get(d, slot), slot)),
                        const SizedBox(width: 8),
                      ],
                    ]),
                  ),
              ],
              if (_s != null && Reminders.supported) ...[
                const SizedBox(height: 8),
                GlassCard(
                  child: Column(children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Morning reminder'),
                      subtitle: Text(_s!.morningSelfie ? 'At ${_s!.morningTime}, tap to change' : 'Off'),
                      value: _s!.morningSelfie,
                      onChanged: (v) async {
                        if (v) await Reminders.requestPermission();
                        _s!.morningSelfie = v;
                        await _s!.save();
                        setState(() {});
                      },
                    ),
                    if (_s!.morningSelfie) ListTile(contentPadding: EdgeInsets.zero, dense: true, title: const Text('Morning time'), trailing: Text(_s!.morningTime), onTap: () => _pickTime(_s!.morningTime, (v) => _s!.morningTime = v)),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Night reminder'),
                      subtitle: Text(_s!.nightSelfie ? 'At ${_s!.nightTime}' : 'Off'),
                      value: _s!.nightSelfie,
                      onChanged: (v) async {
                        if (v) await Reminders.requestPermission();
                        _s!.nightSelfie = v;
                        await _s!.save();
                        setState(() {});
                      },
                    ),
                    if (_s!.nightSelfie) ListTile(contentPadding: EdgeInsets.zero, dense: true, title: const Text('Night time'), trailing: Text(_s!.nightTime), onTap: () => _pickTime(_s!.nightTime, (v) => _s!.nightTime = v)),
                  ]),
                ),
              ],
            ]),
    );
  }

  Widget _slot(Palette p, String t, String slot) {
    final s = _get(t, slot);
    return GlassCard(
      padding: EdgeInsets.zero,
      onTap: () => s == null ? _take(slot) : _view(s),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 190,
          child: s != null
              ? Stack(fit: StackFit.expand, children: [
                  PrivateImage(s.file),
                  Positioned(left: 8, bottom: 8, child: Pill(slot == 'morning' ? '☀️ Morning' : '🌙 Night', color: Colors.white)),
                  Positioned(right: 4, top: 4, child: IconButton.filledTonal(tooltip: 'Retake', onPressed: () => _take(slot), icon: const Icon(Icons.refresh, size: 18))),
                ])
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(slot == 'morning' ? '☀️' : '🌙', style: const TextStyle(fontSize: 34)),
                  const SizedBox(height: 6),
                  Text(slot == 'morning' ? 'Morning selfie' : 'Night selfie', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  Text('Tap to take', style: TextStyle(color: p.muted, fontSize: 12)),
                ]),
        ),
      ),
    );
  }

  Widget _thumb(Palette p, Selfie? s, String slot) => GestureDetector(
        onTap: s == null ? null : () => _view(s),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 72,
            child: s == null ? Container(color: p.surface2, alignment: Alignment.center, child: Text(slot == 'morning' ? '☀️' : '🌙', style: TextStyle(color: p.muted))) : PrivateImage(s.file),
          ),
        ),
      );
}

/// Day 1 next to today, with a slider that wipes from one to the other.
class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key, required this.all});
  final List<Selfie> all;
  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  String _slot = 'morning';
  double _split = 0.5;

  @override
  void initState() {
    super.initState();
    if (!widget.all.any((s) => s.slot == 'morning')) _slot = 'night';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final frames = timelapseFrames(widget.all, slot: _slot);
    final first = frames.firstOrNull, last = frames.lastOrNull;
    final days = first == null || last == null ? 0 : parseIso(last.date).difference(parseIso(first.date)).inDays + 1;
    return AreaPage(
      title: 'Day 1 vs today',
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [ButtonSegment(value: 'morning', label: Text('☀️ Morning')), ButtonSegment(value: 'night', label: Text('🌙 Night'))],
          selected: {_slot},
          onSelectionChanged: (v) => setState(() => _slot = v.first),
        ),
        const SizedBox(height: 14),
        if (first == null || last == null || first == last)
          const EmptyState(emoji: '📸', title: 'Two selfies needed', hint: 'Take a few more and come back to compare.')
        else ...[
          Text('Day 1 (${shortDate(first.date)}) and day $days (${shortDate(last.date)})', textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 3 / 4,
              child: LayoutBuilder(
                builder: (context, c) => Stack(fit: StackFit.expand, children: [
                  PrivateImage(last.file),
                  ClipRect(clipper: _Left(_split), child: PrivateImage(first.file)),
                  Positioned(left: c.maxWidth * _split - 1, top: 0, bottom: 0, child: Container(width: 2, color: Colors.white)),
                  const Positioned(left: 10, top: 10, child: Pill('Day 1', color: Colors.white)),
                  Positioned(right: 10, top: 10, child: Pill('Day $days', color: Colors.white)),
                ]),
              ),
            ),
          ),
          Slider(value: _split, onChanged: (v) => setState(() => _split = v)),
          Text('Slide to wipe between them.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
        ],
      ]),
    );
  }
}

class _Left extends CustomClipper<Rect> {
  _Left(this.f);
  final double f;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * f, size.height);
  @override
  bool shouldReclip(_Left old) => old.f != f;
}

/// Plays the selfies one after another, like a flip book.
class TimelapseScreen extends StatefulWidget {
  const TimelapseScreen({super.key, required this.all});
  final List<Selfie> all;
  @override
  State<TimelapseScreen> createState() => _TimelapseScreenState();
}

class _TimelapseScreenState extends State<TimelapseScreen> {
  String? _slot = 'morning';
  String _range = 'all';
  int _fps = 4;
  int _i = 0;
  Timer? _timer;
  bool _playing = true;

  List<Selfie> get _frames {
    final t = todayIso();
    final from = switch (_range) { 'month' => addDays(t, -30), 'quarter' => addDays(t, -90), _ => null };
    return timelapseFrames(widget.all, slot: _slot, from: from);
  }

  @override
  void initState() {
    super.initState();
    if (!widget.all.any((s) => s.slot == 'morning')) _slot = 'night';
    _start();
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(milliseconds: 1000 ~/ _fps), (_) {
      final n = _frames.length;
      if (n == 0 || !_playing) return;
      setState(() => _i = (_i + 1) % n);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final f = _frames;
    final cur = f.isEmpty ? null : f[_i % f.length];
    return AreaPage(
      title: 'Timelapse',
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (v, l) in [('morning', '☀️ Morning'), ('night', '🌙 Night'), (null, 'Both')])
            ChoiceChip(label: Text(l), selected: _slot == v, onSelected: (_) => setState(() {
                  _slot = v;
                  _i = 0;
                })),
          for (final (v, l) in [('month', '30 days'), ('quarter', '90 days'), ('all', 'All')])
            ChoiceChip(label: Text(l), selected: _range == v, onSelected: (_) => setState(() {
                  _range = v;
                  _i = 0;
                })),
        ]),
        const SizedBox(height: 12),
        if (cur == null)
          const EmptyState(emoji: '🎞️', title: 'No selfies in this range')
        else
          GestureDetector(
            onTap: () => setState(() => _playing = !_playing),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: Stack(fit: StackFit.expand, children: [
                  PrivateImage(cur.file),
                  Positioned(left: 12, bottom: 12, child: Pill('${shortDate(cur.date)}${cur.mood != null ? ' ${_faces[cur.mood! - 1]}' : ''}', color: Colors.white)),
                  Positioned(right: 12, bottom: 12, child: Pill('${(_i % f.length) + 1} / ${f.length}', color: Colors.white)),
                  if (!_playing) const Center(child: Icon(Icons.play_circle_fill_rounded, size: 72, color: Colors.white70)),
                ]),
              ),
            ),
          ),
        const SizedBox(height: 10),
        Row(children: [
          Text('Speed', style: TextStyle(color: p.muted)),
          Expanded(
            child: Slider(
              value: _fps.toDouble(),
              min: 1,
              max: 12,
              divisions: 11,
              label: '$_fps a second',
              onChanged: (v) {
                setState(() => _fps = v.round());
                _start();
              },
            ),
          ),
        ]),
        Text('Tap the picture to pause. Tip: screen-record it to share your glow-up.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
      ]),
    );
  }
}
